<?php

namespace Tests\Feature;

use App\Models\Invoice;
use App\Models\Node;
use App\Models\Plan;
use App\Models\User;
use App\Services\ProvisioningService;
use App\Services\SubscriptionBuilder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Str;
use Tests\TestCase;

class SingboxConfigTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(\Database\Seeders\MvpnSeeder::class);
    }

    private function activeSub(): \App\Models\Subscription
    {
        Node::create([
            'name' => 'Tokyo 1', 'region' => 'tk',
            'public_host' => 'n1.mbuniehub.com', 'api_base' => 'https://x',
            'api_secret' => Str::random(40),
            'reality_pubkey' => 'PBKEY', 'reality_short_id' => 'ab12',
            'reality_sni' => 'www.apple.com',
            'hysteria_port_range' => '20000-30000',
            'hysteria_cert_sha256' => 'AA:BB', 'status' => 'online',
        ]);

        $user = User::factory()->create(['phone' => '+8613800000000']);
        $plan = Plan::where('code', 'm1')->first();
        $inv = Invoice::create([
            'user_id' => $user->id, 'plan_code' => $plan->code, 'provider' => 'cryptomus',
            'currency' => 'cny', 'amount_cents' => $plan->price_cny_cents,
            'status' => 'paid', 'idempotency_key' => Str::uuid(), 'paid_at' => now(),
        ]);

        return app(ProvisioningService::class)->fulfill($inv);
    }

    public function test_singbox_endpoint_returns_a_runnable_config(): void
    {
        $sub = $this->activeSub();

        $resp = $this->getJson("/sub/{$sub->sub_token}?format=singbox&platform=windows")->assertOk();

        $cfg = $resp->json();

        $this->assertSame('tun', $cfg['inbounds'][0]['type']);
        $this->assertTrue($cfg['inbounds'][0]['auto_route']);
        $this->assertSame(1400, $cfg['inbounds'][0]['mtu'], 'UDP (calls) must not fragment on China lines');
        $this->assertContains('192.168.0.0/16', $cfg['inbounds'][0]['route_exclude_address']);
        $this->assertContains('fe80::/10', $cfg['inbounds'][0]['route_exclude_address']);

        $tags = array_column($cfg['outbounds'], 'tag');
        $this->assertContains('proxy', $tags);
        $this->assertContains('auto', $tags);
        $this->assertContains('direct', $tags);

        // one vless + one hysteria2 peer outbound
        $types = array_column($cfg['outbounds'], 'type');
        $this->assertContains('vless', $types);
        $this->assertContains('hysteria2', $types);

        $vless = collect($cfg['outbounds'])->firstWhere('type', 'vless');
        $this->assertSame('www.apple.com', $vless['tls']['server_name']);
        $this->assertSame('PBKEY', $vless['tls']['reality']['public_key']);
        $this->assertTrue($vless['tls']['utls']['enabled']);

        $this->assertSame('proxy', $cfg['route']['final']);
        $this->assertSame('127.0.0.1:9095', $cfg['experimental']['clash_api']['external_controller']);
        $this->assertSame('https://www.apple.com/library/test/success.html', collect($cfg['outbounds'])->firstWhere('tag', 'auto')['url']);

        $this->assertSame('direct-dns', $cfg['dns']['rules'][0]['server']);
        $this->assertContains('n1.mbuniehub.com', $cfg['dns']['rules'][0]['domain']);
        $this->assertContains('n1.mbuniehub.com', $cfg['route']['rules'][2]['domain']);
        $this->assertFalse(collect($cfg['route']['rules'])->contains(fn ($rule) => ($rule['domain_suffix'] ?? null) === ['.cn']));
        $this->assertFalse(collect($cfg['dns']['rules'])->contains(fn ($rule) => ($rule['domain_suffix'] ?? null) === ['.cn']));
    }

    public function test_china_traffic_goes_direct_from_our_own_rule_sets(): void
    {
        $sub = $this->activeSub();

        $cfg = $this->getJson("/sub/{$sub->sub_token}?format=singbox&platform=android")->assertOk()->json();

        $sets = collect($cfg['route']['rule_set'])->keyBy('tag');
        $this->assertSame(url('/rules/geosite-cn.srs'), $sets['geosite-cn']['url']);
        $this->assertSame(url('/rules/geoip-cn.srs'), $sets['geoip-cn']['url']);
        $this->assertSame('direct', $sets['geoip-cn']['download_detour']);
        $this->assertFileExists(public_path('rules/geosite-cn.srs'));
        $this->assertFileExists(public_path('rules/geoip-cn.srs'));

        $this->assertContains(
            ['rule_set' => ['geosite-cn', 'geoip-cn'], 'outbound' => 'direct'],
            $cfg['route']['rules'],
        );
        $this->assertContains(['rule_set' => ['geosite-cn'], 'server' => 'direct-dns'], $cfg['dns']['rules']);
        // Everything else still resolves through the tunnel (no GFW poisoning).
        $this->assertSame('proxy-dns', $cfg['dns']['final']);
        $this->assertSame('proxy', $cfg['dns']['servers'][0]['detour']);
    }

    public function test_live_classroom_traffic_never_goes_through_the_tunnel(): void
    {
        config(['services.mvpn.direct_hosts' => ['live.example.test']]);
        $this->app->instance(SubscriptionBuilder::class, new class extends SubscriptionBuilder
        {
            protected function resolveCidrs(array $hosts): array
            {
                return ['203.0.113.7/32', '2001:db8::7/128'];
            }
        });
        $sub = $this->activeSub();

        foreach (['windows', 'android'] as $platform) {
            foreach (['auto', 'openvpn'] as $protocol) {
                $cfg = $this->getJson("/sub/{$sub->sub_token}?format=singbox&platform={$platform}&protocol={$protocol}")->assertOk()->json();

                // Kept off the TUN by the OS, and sent direct by sing-box where the OS cannot.
                $this->assertContains('203.0.113.7/32', $cfg['inbounds'][0]['route_exclude_address']);
                $this->assertContains('2001:db8::7/128', $cfg['inbounds'][0]['route_exclude_address']);
                $this->assertContains(['domain' => ['live.example.test'], 'outbound' => 'direct'], $cfg['route']['rules']);
                $this->assertContains(['ip_cidr' => ['203.0.113.7/32', '2001:db8::7/128'], 'outbound' => 'direct'], $cfg['route']['rules']);
                $this->assertContains(['domain' => ['live.example.test'], 'server' => 'direct-dns'], $cfg['dns']['rules']);
            }
        }
    }

    public function test_no_direct_hosts_leaves_the_config_unchanged(): void
    {
        config(['services.mvpn.direct_hosts' => []]);
        $sub = $this->activeSub();

        $cfg = $this->getJson("/sub/{$sub->sub_token}?format=singbox&platform=windows")->assertOk()->json();

        $this->assertNotContains('203.0.113.7/32', $cfg['inbounds'][0]['route_exclude_address']);
        $this->assertEmpty(collect($cfg['route']['rules'])->filter(fn ($r) => isset($r['ip_cidr'])));
    }

    public function test_ipv6_host_adds_an_ipv6_server(): void
    {
        $sub = $this->activeSub();

        // No IPv6 host: nothing extra.
        $plain = $this->getJson("/sub/{$sub->sub_token}?format=singbox&platform=windows")->json();
        $this->assertFalse(collect($plain['outbounds'])->contains(fn ($o) => str_contains($o['tag'], '(IPv6)')));

        Node::first()->update(['public_host_v6' => 'n1v6.mbuniehub.com']);
        $cfg = $this->getJson("/sub/{$sub->sub_token}?format=singbox&platform=windows")->assertOk()->json();
        $ob = collect($cfg['outbounds'])->keyBy('tag');

        $this->assertSame('n1v6.mbuniehub.com', $ob['Tokyo 1 (IPv6) · REALITY']['server']);
        $this->assertSame('n1v6.mbuniehub.com', $ob['Tokyo 1 (IPv6) · Hysteria2']['server']);
        $this->assertSame($ob['Tokyo 1 · REALITY']['uuid'], $ob['Tokyo 1 (IPv6) · REALITY']['uuid'], 'same credentials');
        $this->assertSame('n1.mbuniehub.com', $ob['Tokyo 1 · REALITY']['server'], 'IPv4 one unchanged');

        $this->assertSame('urltest', $ob['Tokyo 1 (IPv6)']['type']);
        $this->assertEqualsCanonicalizing(['Tokyo 1 (IPv6) · REALITY', 'Tokyo 1 (IPv6) · Hysteria2'], $ob['Tokyo 1 (IPv6)']['outbounds']);
        $this->assertContains('Tokyo 1 (IPv6)', $ob['proxy']['outbounds']);
        $this->assertContains('Tokyo 1 (IPv6) · REALITY', $ob['auto']['outbounds'], 'Auto can pick IPv6 when it is faster');
        $this->assertContains('n1v6.mbuniehub.com', $cfg['dns']['rules'][0]['domain'], 'resolved directly, not through the tunnel');

        $links = base64_decode($this->get("/sub/{$sub->sub_token}")->getContent());
        $this->assertStringContainsString('@n1v6.mbuniehub.com:', $links);
        $this->assertStringContainsString('#MVPN%20Tokyo%201%20%28IPv6%29', $links);
    }

    public function test_hysteria2_uses_brutal_bandwidth_and_servers_are_retested_every_minute(): void
    {
        $sub = $this->activeSub();

        $cfg = $this->getJson("/sub/{$sub->sub_token}?format=singbox&platform=android")->assertOk()->json();
        $ob = collect($cfg['outbounds'])->keyBy('tag');

        $this->assertSame(20, $ob['Tokyo 1 · Hysteria2']['up_mbps']);
        $this->assertSame(50, $ob['Tokyo 1 · Hysteria2']['down_mbps']);
        $this->assertArrayNotHasKey('up_mbps', $ob['Tokyo 1 · REALITY'], 'Brutal is Hysteria2 only');
        $this->assertSame('1m', $ob['auto']['interval']);
        $this->assertArrayNotHasKey('Tokyo 1 · Hysteria2 Obfs', $ob, 'no obfs until the node reports it');

        // 0 turns Brutal off (back to BBR).
        config(['services.mvpn.hysteria_down_mbps' => 0]);
        $cfg = $this->getJson("/sub/{$sub->sub_token}?format=singbox&platform=android")->json();
        $this->assertArrayNotHasKey('up_mbps', collect($cfg['outbounds'])->firstWhere('tag', 'Tokyo 1 · Hysteria2'));
    }

    public function test_obfuscated_hysteria2_comes_first_and_keeps_the_plain_one(): void
    {
        $sub = $this->activeSub();
        Node::first()->update([
            'public_host_v6' => 'n1v6.mbuniehub.com',
            'hysteria_port' => 8443,
            'hysteria_obfs_port' => 8444,
            'hysteria_obfs_port_range' => '50000-60000',
            'hysteria_obfs_password' => 'SALAMANDER-PW',
        ]);

        $cfg = $this->getJson("/sub/{$sub->sub_token}?format=singbox&platform=android&protocol=auto")->assertOk()->json();
        $ob = collect($cfg['outbounds'])->keyBy('tag');

        $obfs = $ob['Tokyo 1 · Hysteria2 Obfs'];
        $this->assertSame(['type' => 'salamander', 'password' => 'SALAMANDER-PW'], $obfs['obfs']);
        $this->assertSame(8444, $obfs['server_port']);
        $this->assertSame(['50000:60000'], $obfs['server_ports']);
        $this->assertSame($ob['Tokyo 1 · Hysteria2']['password'], $obfs['password'], 'same user credentials');
        $this->assertSame(50, $obfs['down_mbps']);

        $plain = $ob['Tokyo 1 · Hysteria2'];
        $this->assertArrayNotHasKey('obfs', $plain, 'old listener stays plain for old configs');
        $this->assertSame(8443, $plain['server_port']);
        $this->assertSame(['20000:30000'], $plain['server_ports']);

        $this->assertSame('Tokyo 1 · Hysteria2 Obfs', $ob['auto']['outbounds'][0], 'phones try obfs first');
        $this->assertContains('Tokyo 1 · Hysteria2', $ob['auto']['outbounds']);
        $this->assertSame('SALAMANDER-PW', $ob['Tokyo 1 (IPv6) · Hysteria2 Obfs']['obfs']['password']);
        $this->assertSame('n1v6.mbuniehub.com', $ob['Tokyo 1 (IPv6) · Hysteria2 Obfs']['server']);

        $links = base64_decode($this->get("/sub/{$sub->sub_token}")->getContent());
        $this->assertStringContainsString(':8444?', $links);
        $this->assertStringContainsString('obfs=salamander', $links);
        $this->assertStringContainsString('obfs-password=SALAMANDER-PW', $links);
    }

    public function test_android_auto_prefers_hysteria2_desktop_unchanged(): void
    {
        $sub = $this->activeSub();

        $android = $this->getJson("/sub/{$sub->sub_token}?format=singbox&platform=android&protocol=auto")->assertOk()->json();
        $auto = collect($android['outbounds'])->firstWhere('tag', 'auto');
        $this->assertStringContainsString('Hysteria2', $auto['outbounds'][0]);
        $this->assertCount(2, $auto['outbounds'], 'REALITY stays as the fallback');
        $this->assertSame(300, $auto['tolerance']);

        $windows = $this->getJson("/sub/{$sub->sub_token}?format=singbox&platform=windows&protocol=auto")->assertOk()->json();
        $this->assertSame(50, collect($windows['outbounds'])->firstWhere('tag', 'auto')['tolerance']);
    }

    public function test_udp_calls_use_reality_first_and_tcp_keeps_auto(): void
    {
        $sub = $this->activeSub();

        foreach (['windows', 'macos', 'android'] as $platform) {
            $cfg = $this->getJson("/sub/{$sub->sub_token}?format=singbox&platform={$platform}&protocol=auto")->assertOk()->json();
            $ob = collect($cfg['outbounds'])->keyBy('tag');

            $udp = $ob['udp-auto'];
            $this->assertSame('urltest', $udp['type']);
            $this->assertSame('Tokyo 1 · REALITY', $udp['outbounds'][0], 'REALITY first: calls survive blocked UDP');
            $this->assertContains('Tokyo 1 · Hysteria2', $udp['outbounds'], 'Hysteria2 when REALITY fails');
            $this->assertSame(10000, $udp['tolerance'], 'stay on REALITY unless it actually fails');
            $this->assertNotContains('udp-auto', $ob['proxy']['outbounds'], 'not a server in the app list');

            $rules = $cfg['route']['rules'];
            $this->assertSame(['network' => ['udp'], 'outbound' => 'udp-auto'], end($rules), 'after the China-direct rules');
            $this->assertSame('proxy', $cfg['route']['final'], 'TCP still follows the user choice');
        }

        // TCP on phones is still Hysteria2-first (fast); only UDP moved to TCP.
        $android = $this->getJson("/sub/{$sub->sub_token}?format=singbox&platform=android&protocol=auto")->json();
        $auto = collect($android['outbounds'])->firstWhere('tag', 'auto');
        $this->assertStringContainsString('Hysteria2', $auto['outbounds'][0]);

        // A forced protocol has nothing to choose.
        $reality = $this->getJson("/sub/{$sub->sub_token}?format=singbox&platform=windows&protocol=reality")->json();
        $this->assertNull(collect($reality['outbounds'])->firstWhere('tag', 'udp-auto'));
    }

    public function test_udp_can_prefer_hysteria2_with_the_env_switch(): void
    {
        config(['services.mvpn.udp_via' => 'udp']);
        $sub = $this->activeSub();

        $cfg = $this->getJson("/sub/{$sub->sub_token}?format=singbox&platform=android&protocol=auto")->assertOk()->json();
        $udp = collect($cfg['outbounds'])->firstWhere('tag', 'udp-auto');

        $this->assertSame('Tokyo 1 · Hysteria2', $udp['outbounds'][0]);
        $this->assertContains('Tokyo 1 · REALITY', $udp['outbounds']);
    }

    public function test_whatsapp_dns_goes_through_the_tunnel_before_china_direct(): void
    {
        $sub = $this->activeSub();

        $cfg = $this->getJson("/sub/{$sub->sub_token}?format=singbox&platform=android")->assertOk()->json();

        $whatsappAt = null;
        $chinaAt = null;
        foreach ($cfg['dns']['rules'] as $i => $rule) {
            if (($rule['server'] ?? null) === 'proxy-dns' && isset($rule['domain_suffix'])) {
                $whatsappAt = $i;
                $this->assertContains('whatsapp.net', $rule['domain_suffix']);
                $this->assertContains('whatsapp.com', $rule['domain_suffix']);
            }
            if (($rule['server'] ?? null) === 'direct-dns' && ($rule['rule_set'] ?? null) === ['geosite-cn']) {
                $chinaAt = $i;
            }
        }

        $this->assertNotNull($whatsappAt, 'WhatsApp must resolve through the tunnel');
        $this->assertNotNull($chinaAt);
        $this->assertLessThan($chinaAt, $whatsappAt, 'WhatsApp rule must come before the China-direct rule');
    }

    public function test_android_tun_excludes_debug_and_system_packages(): void
    {
        $sub = $this->activeSub();

        $resp = $this->getJson("/sub/{$sub->sub_token}?format=singbox&platform=android")->assertOk();

        $tun = $resp->json('inbounds.0');

        $this->assertArrayNotHasKey('interface_name', $tun);
        $this->assertArrayNotHasKey('strict_route', $tun);
        $this->assertContains('com.mbunie.mvpn', $tun['exclude_package']);
        $this->assertContains('com.android.shell', $tun['exclude_package']);
        // Play Services must stay in the tunnel: blocked in China otherwise,
        // and YouTube needs it.
        $this->assertNotContains('com.google.android.gms', $tun['exclude_package']);
    }

    public function test_ios_gets_a_mobile_tun_not_the_windows_config(): void
    {
        $sub = $this->activeSub();

        $cfg = $this->getJson("/sub/{$sub->sub_token}?format=singbox&platform=ios&protocol=auto")->assertOk()->json();
        $tun = $cfg['inbounds'][0];

        $this->assertSame('gvisor', $tun['stack']);
        $this->assertArrayNotHasKey('interface_name', $tun);
        $this->assertArrayNotHasKey('strict_route', $tun);
        $this->assertArrayNotHasKey('exclude_package', $tun);

        $auto = collect($cfg['outbounds'])->firstWhere('tag', 'auto');
        $this->assertStringContainsString('Hysteria2', $auto['outbounds'][0]);
        $this->assertSame(300, $auto['tolerance']);
    }

    public function test_ios_rule_sets_use_a_direct_http_client_not_download_detour(): void
    {
        $sub = $this->activeSub();

        $cfg = $this->getJson("/sub/{$sub->sub_token}?format=singbox&platform=ios&protocol=auto")->assertOk()->json();

        // sing-box 1.14 warns about download_detour; a named client without
        // dial fields downloads directly.
        $this->assertSame([['tag' => 'direct-http']], $cfg['http_clients']);
        foreach ($cfg['route']['rule_set'] as $set) {
            $this->assertSame('direct-http', $set['http_client']);
            $this->assertArrayNotHasKey('download_detour', $set);
        }
        // China rules unchanged.
        $this->assertContains(
            ['rule_set' => ['geosite-cn', 'geoip-cn'], 'outbound' => 'direct'],
            $cfg['route']['rules'],
        );

        $win = $this->getJson("/sub/{$sub->sub_token}?format=singbox&platform=windows")->assertOk()->json();
        $this->assertArrayNotHasKey('http_clients', $win);
        $this->assertSame('direct', $win['route']['rule_set'][0]['download_detour']);
    }

    public function test_macos_tun_has_no_interface_name(): void
    {
        $sub = $this->activeSub();

        $tun = $this->getJson("/sub/{$sub->sub_token}?format=singbox&platform=macos")->assertOk()->json('inbounds.0');

        // macOS rejects anything but utunN ("bad tun name: mvpn0").
        $this->assertArrayNotHasKey('interface_name', $tun);
        $this->assertSame('gvisor', $tun['stack']);
        $this->assertTrue($tun['strict_route']);
    }

    public function test_openvpn_protocol_returns_endpoint_config(): void
    {
        $sub = $this->activeSub();
        $node = $sub->peers()->with('node')->first()->node;
        $node->update([
            'openvpn_config' => implode("\n", [
                'client',
                'dev tun',
                'proto tcp-client',
                'remote asia8.libaivps.pw 443',
                'remote-cert-tls server',
                'cipher AES-256-GCM',
                'auth SHA256',
                '<ca>',
                '-----BEGIN CERTIFICATE-----',
                'MIIB',
                '-----END CERTIFICATE-----',
                '</ca>',
            ]),
            'openvpn_username' => 'user1',
            'openvpn_password' => 'pass1',
            'openvpn_server_name' => 'asia8.libaivps.pw',
        ]);

        $cfg = $this->getJson("/sub/{$sub->sub_token}?format=singbox&platform=android&protocol=openvpn")
            ->assertOk()
            ->json();

        $this->assertSame('openvpn-client', $cfg['endpoints'][0]['type']);
        $this->assertSame('asia8.libaivps.pw', $cfg['endpoints'][0]['server']);
        $this->assertSame(443, $cfg['endpoints'][0]['server_port']);
        $this->assertSame('tcp', $cfg['endpoints'][0]['network']);
        $this->assertSame('user1', $cfg['endpoints'][0]['username']);
        $this->assertArrayNotHasKey('cipher', $cfg['endpoints'][0]);
        $this->assertSame(['AES-256-GCM', 'AES-128-GCM'], $cfg['endpoints'][0]['data_ciphers']);
        $this->assertSame('ovpn-dns', $cfg['dns']['final']);
        $this->assertSame('direct', $cfg['route']['final']);
    }

    public function test_node_priority_controls_fallback_order(): void
    {
        $sub = $this->activeSub();
        $primary = $sub->peers()->with('node')->first()->node;
        $primary->update(['priority' => 10]);

        Node::create([
            'name' => 'Backup 1', 'region' => 'sg',
            'public_host' => 'n2.mbuniehub.com', 'api_base' => 'https://n2',
            'api_secret' => Str::random(40),
            'reality_pubkey' => 'PBKEY2', 'reality_short_id' => 'cd34',
            'reality_sni' => 'www.apple.com',
            'hysteria_port_range' => '21000-31000',
            'hysteria_cert_sha256' => 'CC:DD', 'status' => 'online',
            'priority' => 100,
        ]);

        app(ProvisioningService::class)->syncAllActive();

        $cfg = $this->getJson("/sub/{$sub->sub_token}?format=singbox&platform=android")->assertOk()->json();
        $auto = collect($cfg['outbounds'])->firstWhere('tag', 'auto');

        $this->assertStringStartsWith('Tokyo 1', $auto['outbounds'][0]);
        $this->assertStringStartsWith('Tokyo 1', $auto['outbounds'][1]);
        $this->assertStringStartsWith('Backup 1', $auto['outbounds'][2]);
        $this->assertStringStartsWith('Backup 1', $auto['outbounds'][3]);
    }

    public function test_default_format_still_returns_share_links(): void
    {
        $sub = $this->activeSub();

        $body = $this->get("/sub/{$sub->sub_token}")->assertOk()->getContent();
        $decoded = base64_decode($body);

        $this->assertStringContainsString('vless://', $decoded);
        $this->assertStringContainsString('hysteria2://', $decoded);
    }
}
