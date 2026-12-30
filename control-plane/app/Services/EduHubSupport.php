<?php

namespace App\Services;

use App\Http\Middleware\VerifyPartnerSignature;
use Illuminate\Http\Client\ConnectionException;
use Illuminate\Http\Client\Response;
use Illuminate\Support\Facades\Http;

/**
 * The support inbox lives in MbunieEduHub. Every call is signed with the
 * partner secret both systems already share.
 */
class EduHubSupport
{
    /** @param  array<string,mixed>  $data  Null when EduHub could not be reached. */
    public function call(string $action, array $data): ?Response
    {
        $secret = (string) config('services.eduhub.partner_secret');
        if (strlen($secret) < 32) {
            return null;
        }

        $uri = '/api/partner/vpn/chat/'.$action;
        $body = (string) json_encode($data, JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE);
        $ts = time();

        try {
            return Http::timeout((int) config('services.eduhub.timeout', 15))
                ->withHeaders([
                    'Accept' => 'application/json',
                    'X-Mvpn-Timestamp' => (string) $ts,
                    'X-Mvpn-Signature' => VerifyPartnerSignature::sign($secret, $ts, 'POST', $uri, $body),
                ])
                ->withBody($body, 'application/json')
                ->post(rtrim((string) config('services.eduhub.url'), '/').$uri);
        } catch (ConnectionException $e) {
            report($e);

            return null;
        }
    }
}
