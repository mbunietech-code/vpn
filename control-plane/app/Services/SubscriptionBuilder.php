<?php

namespace App\Services;

use App\Models\Subscription;
use Illuminate\Support\Facades\Cache;

/**
 * Builds the client subscription payload for /sub/{token}.
 *
 *  - build()        → base64 of vless:// / hysteria2:// share links
 *                     (Hiddify / v2rayN / stock sing-box import).
 *  - buildSingbox() → a complete sing-box client config the MVPN desktop
 *                     engine runs directly (`sing-box run -c`).
 *
 * The token is opaque and reveals no user identity (FR-NEW-05).
 */
class SubscriptionBuilder
{
    /** @return \Illuminate\Support\Collection<int,\App\Models\Peer> */
    private function activePeers(Subscription $sub)
    {
        return $sub->peers()
            ->where('status', 'active')
            ->with('node')
            ->get()
            ->filter(fn ($p) => $p->node && $p->node->isUsable())
            ->sortBy([
                fn ($a, $b) => ($a->node->priority ?? 100) <=> ($b->node->priority ?? 100),
                fn ($a, $b) => strcmp($a->node->region, $b->node->region),
                fn ($a, $b) => strcmp($a->node->name, $b->node->name),
            ])
            ->values();
    }

    /** Hysteria2 Brutal speeds (see services.mvpn.hysteria_*_mbps); empty = BBR. */
    private function hysteriaBandwidth(): array
    {
        $up = (int) config('services.mvpn.hysteria_up_mbps', 0);
        $down = (int) config('services.mvpn.hysteria_down_mbps', 0);

        return $up > 0 && $down > 0 ? ['up_mbps' => $up, 'down_mbps' => $down] : [];
    }

    /**
     * Our own services that always go direct, never through the tunnel: the live
     * classroom (its video is real-time UDP, which stutters inside a tunnel and
     * would only come back out on the same server anyway).
     *
     * @return array{hosts: list<string>, cidrs: list<string>}
     */
    private function directBypass(): array
    {
        $hosts = array_values(array_filter((array) config('services.mvpn.direct_hosts', [])));
        if (! $hosts) {
            return ['hosts' => [], 'cidrs' => []];
        }

        $key = 'mvpn.direct_cidrs.'.md5(implode(',', $hosts));
        $cidrs = Cache::get($key);
        if (! is_array($cidrs)) {
            $cidrs = $this->resolveCidrs($hosts);
            // A failed lookup is retried on the next config, not remembered.
            if ($cidrs) {
                Cache::put($key, $cidrs, now()->addMinutes(10));
            }
        }

        return ['hosts' => $hosts, 'cidrs' => $cidrs];
    }

    /**
     * IPv4 and IPv6 addresses of the hosts, as single-address ranges.
     *
     * @param  list<string>  $hosts
     * @return list<string>
     */
    protected function resolveCidrs(array $hosts): array
    {
        $cidrs = [];
        foreach ($hosts as $host) {
            foreach (@dns_get_record($host, DNS_A | DNS_AAAA) ?: [] as $record) {
                if (! empty($record['ip'])) {
                    $cidrs[] = $record['ip'].'/32';
                }
                if (! empty($record['ipv6'])) {
                    $cidrs[] = $record['ipv6'].'/128';
                }
            }
        }

        return array_values(array_unique($cidrs));
    }

    /**
     * The same bypass for a config: kept off the TUN by the OS (route_exclude_address)
     * and, where an OS ignores that, sent direct by sing-box (by name and by address).
     *
     * @param  array<string,mixed>  $tunInbound
     * @return array{0: array<string,mixed>, 1: list<array<string,mixed>>, 2: list<array<string,mixed>>}
     */
    private function applyDirectBypass(array $tunInbound): array
    {
        ['hosts' => $hosts, 'cidrs' => $cidrs] = $this->directBypass();
        if ($cidrs) {
            $tunInbound['route_exclude_address'] = array_values(array_unique(array_merge($tunInbound['route_exclude_address'] ?? [], $cidrs)));
        }
        $dnsRules = $hosts ? [['domain' => $hosts, 'server' => 'direct-dns']] : [];
        $routeRules = array_merge(
            $hosts ? [['domain' => $hosts, 'outbound' => 'direct']] : [],
            $cidrs ? [['ip_cidr' => $cidrs, 'outbound' => 'direct']] : [],
        );

        return [$tunInbound, $dnsRules, $routeRules];
    }

    public function build(Subscription $sub): string
    {
        $links = [];

        foreach ($this->activePeers($sub) as $peer) {
            $node = $peer->node;
            $tag = rawurlencode("MVPN {$node->name}");
            $tagV6 = rawurlencode("MVPN {$node->name} (IPv6)");

            if ($peer->protocol === 'vless-reality') {
                $host = $node->cdn_host ?: $node->public_host;
                $query = http_build_query([
                    'type' => 'tcp',
                    'security' => 'reality',
                    'sni' => $node->reality_sni,
                    'fp' => 'chrome',
                    'pbk' => $node->reality_pubkey,
                    'sid' => $node->reality_short_id,
                    'flow' => 'xtls-rprx-vision',
                    'encryption' => 'none',
                ]);
                $links[] = "vless://{$peer->remote_id}@{$host}:{$node->reality_port}?{$query}#{$tag}";
                if ($node->public_host_v6) {
                    $links[] = "vless://{$peer->remote_id}@{$node->public_host_v6}:{$node->reality_port}?{$query}#{$tagV6}";
                }
            }

            if ($peer->protocol === 'hysteria2') {
                $query = http_build_query([
                    'sni' => $node->reality_sni,
                    'insecure' => 1,
                    'pinSHA256' => $node->hysteria_cert_sha256,
                    'mport' => $node->hysteria_port_range,
                ]);
                if ($node->hysteria_obfs_port && $node->hysteria_obfs_password) {
                    $obfsQuery = http_build_query([
                        'sni' => $node->reality_sni,
                        'insecure' => 1,
                        'pinSHA256' => $node->hysteria_cert_sha256,
                        'mport' => $node->hysteria_obfs_port_range,
                        'obfs' => 'salamander',
                        'obfs-password' => $node->hysteria_obfs_password,
                    ]);
                    $obfsTag = rawurlencode("MVPN {$node->name} Obfs");
                    $links[] = "hysteria2://{$peer->secret}@{$node->public_host}:{$node->hysteria_obfs_port}?{$obfsQuery}#{$obfsTag}";
                }
                $links[] = "hysteria2://{$peer->secret}@{$node->public_host}:{$node->hysteria_port}?{$query}#{$tag}";
                if ($node->public_host_v6) {
                    $links[] = "hysteria2://{$peer->secret}@{$node->public_host_v6}:{$node->hysteria_port}?{$query}#{$tagV6}";
                }
            }
        }

        return base64_encode(implode("\n", $links));
    }

    /**
     * Full sing-box client config. `stack` differs per platform:
     *   windows/linux → "mixed",  macos/android/ios → "gvisor".
     *   (macOS "system": IPv4 TCP died, its NAT replies to 172.19.0.2 left via en0.)
     *
     * @return array<string,mixed>
     */
    public function buildSingbox(Subscription $sub, string $platform = 'windows', string $protocol = 'auto'): array
    {
        if ($protocol === 'openvpn') {
            return $this->buildOpenVpnSingbox($sub, $platform);
        }

        $proxyOutbounds = [];   // per-peer outbound tags
        $outbounds = [];
        $nodeHosts = [];
        $nodeByTag = [];

        foreach ($this->activePeers($sub) as $peer) {
            $node = $peer->node;

            // Honour an explicit protocol preference from the client.
            if ($protocol === 'reality' && $peer->protocol !== 'vless-reality') {
                continue;
            }
            if ($protocol === 'hysteria2' && $peer->protocol !== 'hysteria2') {
                continue;
            }

            if ($peer->protocol === 'vless-reality') {
                $nodeHosts[] = $node->cdn_host ?: $node->public_host;
                $tag = "{$node->name} · REALITY";
                $proxyOutbounds[] = $tag;
                $nodeByTag[$tag] = $node;
                $outbounds[] = [
                    'type' => 'vless',
                    'tag' => $tag,
                    'server' => $node->cdn_host ?: $node->public_host,
                    'server_port' => (int) $node->reality_port,
                    'uuid' => $peer->remote_id,
                    'flow' => 'xtls-rprx-vision',
                    'packet_encoding' => 'xudp',
                    'tls' => [
                        'enabled' => true,
                        'server_name' => $node->reality_sni,
                        'utls' => ['enabled' => true, 'fingerprint' => 'chrome'],
                        'reality' => [
                            'enabled' => true,
                            'public_key' => $node->reality_pubkey,
                            'short_id' => $node->reality_short_id,
                        ],
                    ],
                ];
            }

            if ($peer->protocol === 'hysteria2') {
                $nodeHosts[] = $node->public_host;
                $hy = [
                    'type' => 'hysteria2',
                    'server' => $node->public_host,
                    'server_port' => (int) $node->hysteria_port,
                    'password' => $peer->secret,
                    'tls' => [
                        'enabled' => true,
                        'server_name' => $node->reality_sni,
                        'insecure' => true,
                    ],
                ];
                if ($node->hysteria_cert_sha256) {
                    $hy['tls']['certificate'] = [];
                }
                $hy += $this->hysteriaBandwidth();

                // Salamander-obfuscated twin first (random-looking UDP, not
                // QUIC), on its own port; the plain one stays as a fallback.
                if ($node->hysteria_obfs_port && $node->hysteria_obfs_password) {
                    $obfs = $hy;
                    $obfs['tag'] = "{$node->name} · Hysteria2 Obfs";
                    $obfs['server_port'] = (int) $node->hysteria_obfs_port;
                    $obfs['obfs'] = ['type' => 'salamander', 'password' => $node->hysteria_obfs_password];
                    if ($node->hysteria_obfs_port_range) {
                        $obfs['server_ports'] = [str_replace('-', ':', $node->hysteria_obfs_port_range)];
                    }
                    $proxyOutbounds[] = $obfs['tag'];
                    $nodeByTag[$obfs['tag']] = $node;
                    $outbounds[] = $obfs;
                }

                $hy['tag'] = "{$node->name} · Hysteria2";
                if ($node->hysteria_port_range) {
                    $hy['server_ports'] = [str_replace('-', ':', $node->hysteria_port_range)];
                }
                $proxyOutbounds[] = $hy['tag'];
                $nodeByTag[$hy['tag']] = $node;
                $outbounds[] = $hy;
            }
        }

        // IPv6 copies of the same REALITY / Hysteria2 peers through the node's
        // AAAA-only host. China university networks (CERNET) lose ~25% of IPv4
        // packets abroad but often have a far better IPv6 path. They join
        // `auto` (a client without IPv6 just fails their probe) and get their
        // own "<node> (IPv6)" group the app can pick from the server list.
        $v6Groups = [];
        foreach ($outbounds as $ob) {
            $node = $nodeByTag[$ob['tag']] ?? null;
            if (! $node?->public_host_v6 || ! in_array($ob['type'], ['vless', 'hysteria2'], true)) {
                continue;
            }
            $group = "{$node->name} (IPv6)";
            $v6 = $ob;
            // Same suffix as the IPv4 one ("REALITY", "Hysteria2", "Hysteria2 Obfs").
            $v6['tag'] = $group.' · '.substr($ob['tag'], strlen("{$node->name} · "));
            $v6['server'] = $node->public_host_v6;
            $outbounds[] = $v6;
            $proxyOutbounds[] = $v6['tag'];
            $nodeHosts[] = $node->public_host_v6;
            $v6Groups[$group][] = $v6['tag'];
        }

        // OpenVPN as one more server the user can pick ("Kuala Lumpur 1 ·
        // OpenVPN"). Only in the selector, not in `auto`: Auto keeps choosing
        // between REALITY and Hysteria2. An unreachable OpenVPN endpoint just
        // stays "not ready" and does not stop sing-box. The iPhone sing-box
        // app may be older than 1.14 (no openvpn-client), so it is left out.
        $openVpnEndpoints = [];
        if ($protocol === 'auto' && $platform !== 'ios') {
            foreach ($this->openVpnProfiles($sub) as ['node' => $node, 'profile' => $profile]) {
                $endpoint = $this->openVpnEndpointFromProfile($node, $profile);
                if (! $endpoint) {
                    continue;
                }
                // Route only through the selector: redirect_gateway would pull
                // all IPv4 traffic onto OpenVPN whatever the user picked.
                $endpoint['redirect_gateway'] = false;
                unset($endpoint['redirect_gateway_flags']);
                $nodeHosts[] = $endpoint['server'];
                $openVpnEndpoints[] = $endpoint;
            }
        }

        $nodeHosts = array_values(array_unique(array_filter($nodeHosts)));
        $bootstrapDnsRules = $nodeHosts
            ? [['domain' => $nodeHosts, 'server' => 'direct-dns']]
            : [];
        $bootstrapRouteRules = $nodeHosts
            ? [['domain' => $nodeHosts, 'outbound' => 'direct']]
            : [];

        // Phones: Hysteria2 first, and only leave it for REALITY when REALITY is
        // clearly faster (or Hysteria2 fails its test, e.g. UDP blocked). On
        // phones REALITY often wins the latency probe by a few ms yet browses
        // much slower; urltest keeps the earlier member unless another beats
        // it by more than `tolerance`.
        $preferHysteria = in_array($platform, ['android', 'ios'], true);
        if ($preferHysteria) {
            // Within each node only — node priority order is kept.
            $nodeOrder = [];
            foreach ($proxyOutbounds as $tag) {
                $nodeOrder[strstr($tag, ' · ', true) ?: $tag] ??= count($nodeOrder);
            }
            usort($proxyOutbounds, fn ($a, $b) => [$nodeOrder[strstr($a, ' · ', true) ?: $a], ! str_contains($a, 'Hysteria2')]
                <=> [$nodeOrder[strstr($b, ' · ', true) ?: $b], ! str_contains($b, 'Hysteria2')]);
        }

        // UDP (WhatsApp and other voice/video calls) gets its own group.
        // In China UDP is often blocked or throttled while TCP 443 still works,
        // so the default sends UDP through REALITY, which carries datagrams
        // inside TCP. A very high tolerance keeps urltest on the first member
        // unless it actually fails its probe: a faster Hysteria2 must not pull
        // calls back onto blocked UDP. Set MVPN_UDP_VIA=udp to try native
        // Hysteria2 first instead (better when UDP is not filtered).
        $udpGroup = null;
        $hysteriaTags = array_values(array_filter($proxyOutbounds, fn ($t) => str_contains($t, 'Hysteria2')));
        $otherTags = array_values(array_filter($proxyOutbounds, fn ($t) => ! str_contains($t, 'Hysteria2')));
        if ($protocol === 'auto' && $hysteriaTags && $otherTags) {
            $udpFirst = config('services.mvpn.udp_via', 'tcp') === 'udp'
                ? array_merge($hysteriaTags, $otherTags)
                : array_merge($otherTags, $hysteriaTags);
            $udpGroup = [
                'type' => 'urltest',
                'tag' => 'udp-auto',
                'outbounds' => array_merge($udpFirst, array_column($openVpnEndpoints, 'tag')),
                'url' => 'https://www.apple.com/library/test/success.html',
                'interval' => config('services.mvpn.urltest_interval', '1m'),
                'tolerance' => 10000,
            ];
        }

        // Selector + auto (urltest) sit in front of the peers.
        $selectorMembers = array_merge(['auto'], $proxyOutbounds, array_keys($v6Groups), array_column($openVpnEndpoints, 'tag'));
        $v6GroupOutbounds = [];
        foreach ($v6Groups as $group => $members) {
            $v6GroupOutbounds[] = [
                'type' => 'urltest',
                'tag' => $group,
                'outbounds' => $members,
                'url' => 'https://www.apple.com/library/test/success.html',
                'interval' => config('services.mvpn.urltest_interval', '1m'),
                'tolerance' => $preferHysteria ? 300 : 50,
            ];
        }

        $tunInbound = [
            'type' => 'tun',
            'tag' => 'tun-in',
            'address' => ['172.19.0.1/30', 'fdfe:dcba:9876::1/126'],
            'auto_route' => true,
            // 1400 leaves room for the tunnel header on China's 1492/1480
            // paths. TCP clamps MSS; UDP (calls) does not, so a 9000 MTU
            // silently drops the larger datagrams.
            'mtu' => 1400,
            'route_exclude_address' => [
                '10.0.0.0/8',
                '100.64.0.0/10',
                '169.254.0.0/16',
                '172.16.0.0/12',
                '192.168.0.0/16',
                '224.0.0.0/4',
                '255.255.255.255/32',
                'fc00::/7',
                'fe80::/10',
                'ff00::/8',
            ],
            'stack' => match ($platform) { 'macos', 'android', 'ios' => 'gvisor', default => 'mixed' },
        ];

        // iOS: the Network Extension owns the interface; desktop-only options break it.
        if (! in_array($platform, ['android', 'ios'], true)) {
            // macOS only accepts utunN names; sing-box picks a free one.
            if ($platform !== 'macos') {
                $tunInbound['interface_name'] = 'mvpn0';
            }
            $tunInbound['strict_route'] = true;
        } elseif ($platform === 'android') {
            $tunInbound['exclude_package'] = [
                'com.mbunie.mvpn',
                'com.android.shell',
                'com.android.settings',
                // Not com.google.android.gms: Play Services outside the tunnel
                // is blocked in China, and YouTube needs it to verify the device.
            ];
        }
        [$tunInbound, $directDnsRules, $directRouteRules] = $this->applyDirectBypass($tunInbound);

        $config = [
            'log' => ['level' => 'warn', 'timestamp' => true],
            'dns' => [
                'servers' => [
                    [
                        'type' => 'https',
                        'tag' => 'proxy-dns',
                        'server' => '1.1.1.1',
                        'path' => '/dns-query',
                        'detour' => 'proxy',
                    ],
                    [
                        'type' => 'https',
                        'tag' => 'direct-dns',
                        'server' => '223.5.5.5',
                        'path' => '/dns-query',
                    ],
                ],
                // Chinese domains resolve locally (fast, correct CDN answers);
                // everything else goes through the tunnel so the GFW cannot
                // poison it. WhatsApp is named explicitly: a poisoned answer
                // sends the app to a blocked IP even when the tunnel is up.
                'rules' => array_merge($bootstrapDnsRules, $directDnsRules, [
                    ['domain_suffix' => [
                        'whatsapp.net', 'whatsapp.com', 'wa.me',
                        'whatsappbrand.com', 'fbcdn.net',
                    ], 'server' => 'proxy-dns'],
                    ['rule_set' => ['geosite-cn'], 'server' => 'direct-dns'],
                ]),
                'final' => 'proxy-dns',
                'strategy' => 'prefer_ipv4',
            ],
            'inbounds' => [$tunInbound],
            'outbounds' => array_merge([
                [
                    'type' => 'selector',
                    'tag' => 'proxy',
                    'outbounds' => $selectorMembers,
                    'default' => 'auto',
                ],
                [
                    'type' => 'urltest',
                    'tag' => 'auto',
                    'outbounds' => $proxyOutbounds ?: ['direct'],
                    'url' => 'https://www.apple.com/library/test/success.html',
                    'interval' => config('services.mvpn.urltest_interval', '1m'),
                    'tolerance' => $preferHysteria ? 300 : 50,
                ],
            ], $udpGroup ? [$udpGroup] : [], $v6GroupOutbounds, $outbounds, [
                ['type' => 'direct', 'tag' => 'direct'],
            ]),
            'route' => [
                'rules' => array_merge([
                    ['action' => 'sniff'],
                    ['protocol' => 'dns', 'action' => 'hijack-dns'],
                ], $bootstrapRouteRules, $directRouteRules, [
                    ['ip_is_private' => true, 'outbound' => 'direct'],
                    // Mainland China sites go direct: they are slow or
                    // unreachable from the foreign node.
                    ['rule_set' => ['geosite-cn', 'geoip-cn'], 'outbound' => 'direct'],
                ], $udpGroup ? [['network' => ['udp'], 'outbound' => 'udp-auto']] : []),
                'rule_set' => $this->chinaRuleSets($platform),
                'final' => 'proxy',
                'auto_detect_interface' => true,
                // sing-box >= 1.14 refuses to start without a resolver for
                // domain dial fields (node hosts).
                'default_domain_resolver' => 'direct-dns',
            ],
            'experimental' => [
                'clash_api' => [
                    'external_controller' => '127.0.0.1:9095',
                ],
                'cache_file' => ['enabled' => true],
            ],
        ];
        if ($openVpnEndpoints) {
            $config['endpoints'] = $openVpnEndpoints;
        }
        if ($platform === 'ios') {
            // The rule sets' download client (see chinaRuleSets): no dial
            // fields, so it connects directly, not through the tunnel.
            $config['http_clients'] = [['tag' => 'direct-http']];
        }

        return $config;
    }

    /**
     * OpenVPN profile per node: the subscription's own certificate when the
     * node agent has issued it, else the node's shared profile (older nodes).
     *
     * @return array<int,array{node:\App\Models\Node,profile:string}>
     */
    public function openVpnProfiles(Subscription $sub): array
    {
        $peers = $this->activePeers($sub);
        $out = [];

        foreach ($peers as $peer) {
            if ($peer->protocol === 'openvpn' && filled($peer->openvpn_profile)) {
                $out[$peer->node_id] ??= ['node' => $peer->node, 'profile' => (string) $peer->openvpn_profile];
            }
        }
        foreach ($peers as $peer) {
            if (filled($peer->node->openvpn_config)) {
                $out[$peer->node_id] ??= ['node' => $peer->node, 'profile' => (string) $peer->node->openvpn_config];
            }
        }

        return array_values($out);
    }

    /** @return array<string,mixed> */
    private function buildOpenVpnSingbox(Subscription $sub, string $platform): array
    {
        $endpoints = [];
        $nodeHosts = [];

        foreach ($this->openVpnProfiles($sub) as ['node' => $node, 'profile' => $profile]) {
            $endpoint = $this->openVpnEndpointFromProfile($node, $profile);
            if (! $endpoint) {
                continue;
            }
            $nodeHosts[] = $endpoint['server'];
            $endpoints[] = $endpoint;
        }

        if (! $endpoints) {
            return $this->buildSingbox($sub, $platform, 'reality');
        }

        $tunInbound = [
            'type' => 'tun',
            'tag' => 'tun-in',
            'address' => ['172.19.0.1/30', 'fdfe:dcba:9876::1/126'],
            'auto_route' => true,
            // 1400 leaves room for the tunnel header on China's 1492/1480
            // paths. TCP clamps MSS; UDP (calls) does not, so a 9000 MTU
            // silently drops the larger datagrams.
            'mtu' => 1400,
            'route_exclude_address' => [
                '10.0.0.0/8',
                '100.64.0.0/10',
                '169.254.0.0/16',
                '172.16.0.0/12',
                '192.168.0.0/16',
                '224.0.0.0/4',
                '255.255.255.255/32',
                'fc00::/7',
                'fe80::/10',
                'ff00::/8',
            ],
            'stack' => match ($platform) { 'macos', 'android', 'ios' => 'gvisor', default => 'mixed' },
        ];

        // iOS: the Network Extension owns the interface; desktop-only options break it.
        if (! in_array($platform, ['android', 'ios'], true)) {
            // macOS only accepts utunN names; sing-box picks a free one.
            if ($platform !== 'macos') {
                $tunInbound['interface_name'] = 'mvpn0';
            }
            $tunInbound['strict_route'] = true;
        } elseif ($platform === 'android') {
            $tunInbound['exclude_package'] = [
                'com.mbunie.mvpn',
                'com.android.shell',
                'com.android.settings',
                // Not com.google.android.gms: Play Services outside the tunnel
                // is blocked in China, and YouTube needs it to verify the device.
            ];
        }

        $nodeHosts = array_values(array_unique(array_filter($nodeHosts)));
        [$tunInbound, $directDnsRules, $directRouteRules] = $this->applyDirectBypass($tunInbound);

        return [
            'log' => ['level' => 'warn', 'timestamp' => true],
            'dns' => [
                'servers' => [
                    [
                        'type' => 'openvpn',
                        'tag' => 'ovpn-dns',
                        'endpoint' => $endpoints[0]['tag'] ?? 'ovpn-client',
                        'accept_default_resolvers' => true,
                        'accept_search_domain' => true,
                    ],
                    [
                        'type' => 'https',
                        'tag' => 'direct-dns',
                        'server' => '223.5.5.5',
                        'path' => '/dns-query',
                    ],
                ],
                'rules' => array_merge($directDnsRules, [
                    [
                        'preferred_by' => 'ovpn-dns',
                        'action' => 'route',
                        'server' => 'ovpn-dns',
                    ],
                ]),
                'final' => 'ovpn-dns',
                'strategy' => 'prefer_ipv4',
            ],
            'inbounds' => [$tunInbound],
            'endpoints' => $endpoints,
            'outbounds' => [
                ['type' => 'direct', 'tag' => 'direct'],
            ],
            'route' => [
                'rules' => array_merge([
                    ['action' => 'sniff'],
                    ['protocol' => 'dns', 'action' => 'hijack-dns'],
                ], $nodeHosts ? [
                    ['domain' => $nodeHosts, 'outbound' => 'direct'],
                ] : [], $directRouteRules, [
                    ['ip_is_private' => true, 'outbound' => 'direct'],
                ]),
                'final' => 'direct',
                'auto_detect_interface' => true,
                'default_domain_resolver' => 'direct-dns',
            ],
            'experimental' => [
                'clash_api' => [
                    'external_controller' => '127.0.0.1:9095',
                ],
                'cache_file' => ['enabled' => true],
            ],
        ];
    }

    /**
     * China rule sets, served from our own host: GitHub is often blocked in
     * China, and a remote rule set that cannot load stops sing-box starting.
     * Refresh public/rules/ with control-plane/scripts/fetch-rulesets.sh.
     *
     * iPhone (the sing-box app, 1.14+): `http_client` naming a direct client.
     * sing-box 1.14 deprecated `download_detour` and shows a warning for it;
     * `http_client: {detour: direct}` would fail ("detour to an empty direct
     * outbound"). Other platforms keep `download_detour`: our apps turn these
     * into local files before the engine starts, and older engines (< 1.14)
     * reject `http_client`.
     *
     * @return array<int,array<string,string>>
     */
    private function chinaRuleSets(string $platform = 'windows'): array
    {
        return array_map(fn (string $tag) => [
            'type' => 'remote',
            'tag' => $tag,
            'format' => 'binary',
            'url' => url("/rules/{$tag}.srs"),
            ...($platform === 'ios'
                ? ['http_client' => 'direct-http']
                : ['download_detour' => 'direct']),
        ], ['geosite-cn', 'geoip-cn']);
    }

    /** @return array<string,mixed>|null */
    private function openVpnEndpointFromProfile($node, string $profile): ?array
    {
        $directives = $this->parseOpenVpnDirectives($profile);
        $remote = $directives['remote'][0] ?? null;
        if (! $remote || count($remote) < 2) {
            return null;
        }

        $network = strtolower($remote[2] ?? $this->firstArg($directives, 'proto') ?? 'udp');
        $network = str_contains($network, 'tcp') ? 'tcp' : 'udp';

        $endpoint = [
            'type' => 'openvpn-client',
            'tag' => "{$node->name} · OpenVPN",
            'mode' => 'tls',
            'server' => $remote[0],
            'server_port' => (int) $remote[1],
            'network' => $network,
            'username' => (string) ($node->openvpn_username ?? ''),
            'password' => (string) ($node->openvpn_password ?? ''),
            'auth_retry' => 'nointeract',
            'redirect_gateway' => true,
            'redirect_gateway_flags' => ['def1'],
            'block_ipv6' => true,
            'tls' => [
                'server_name' => $node->openvpn_server_name ?: $remote[0],
                'server_name_type' => 'name',
            ],
        ];

        if ($auth = $this->firstArg($directives, 'auth')) {
            $endpoint['auth'] = $auth;
        }
        // Old profiles only say `cipher X`; the servers negotiate AES-GCM.
        $dataCiphers = $this->firstArg($directives, 'data-ciphers') ?? 'AES-256-GCM:AES-128-GCM';
        $endpoint['data_ciphers'] = array_values(array_filter(explode(':', $dataCiphers)));
        if ($fallback = $this->firstArg($directives, 'data-ciphers-fallback')) {
            $endpoint['data_ciphers_fallback'] = $fallback;
        }
        if ($mss = $this->firstArg($directives, 'mssfix')) {
            $endpoint['mss_fix'] = (int) $mss;
        }
        if (($directives['remote-cert-tls'][0][0] ?? null) === 'server') {
            $endpoint['tls']['remote_certificate_tls'] = 'server';
        }
        if ($cert = $directives['<ca>'][0][0] ?? null) {
            $endpoint['tls']['certificate'] = [$cert];
        }
        if ($cert = $directives['<cert>'][0][0] ?? null) {
            $endpoint['tls']['client_certificate'] = [$cert];
        }
        if ($key = $directives['<key>'][0][0] ?? null) {
            $endpoint['tls']['client_key'] = [$key];
        }
        // sing-box spells these tls_auth / tls_crypt and takes a direction
        // name; "tls-crypt" made the endpoint refuse to start (seen 2026-10-19).
        if ($ta = $directives['<tls-auth>'][0][0] ?? null) {
            $endpoint['tls']['control_wrap'] = [
                'type' => 'tls_auth',
                'key' => [$ta],
                'direction' => ($this->firstArg($directives, 'key-direction') ?? '1') === '0' ? 'server' : 'client',
            ];
        }
        if ($tc = $directives['<tls-crypt>'][0][0] ?? null) {
            $endpoint['tls']['control_wrap'] = [
                'type' => 'tls_crypt',
                'key' => [$tc],
            ];
        }

        return $endpoint;
    }

    /** @return array<string,array<int,array<int,string>>> */
    private function parseOpenVpnDirectives(string $profile): array
    {
        $result = [];
        $lines = preg_split('/\R/', $profile) ?: [];
        $inline = null;
        $buffer = [];

        foreach ($lines as $raw) {
            $line = trim($raw);
            if ($line === '' || str_starts_with($line, '#') || str_starts_with($line, ';')) {
                continue;
            }
            if ($inline) {
                if ($line === '</'.$inline.'>') {
                    $result['<'.$inline.'>'][] = [implode("\n", $buffer)];
                    $inline = null;
                    $buffer = [];
                } else {
                    $buffer[] = $raw;
                }
                continue;
            }
            if (preg_match('/^<(ca|cert|key|tls-auth|tls-crypt)>$/', $line, $m)) {
                $inline = $m[1];
                $buffer = [];
                continue;
            }

            $parts = preg_split('/\s+/', $line) ?: [];
            $key = strtolower(array_shift($parts));
            $result[$key][] = $parts;
        }

        return $result;
    }

    /** @param array<string,array<int,array<int,string>>> $directives */
    private function firstArg(array $directives, string $key): ?string
    {
        return $directives[$key][0][0] ?? null;
    }
}
