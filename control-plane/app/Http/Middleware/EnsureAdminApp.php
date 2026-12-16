<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/**
 * Only the Mbunie Admin app, signed in as a live admin. Customer app tokens
 * carry the "*" ability, so the token is checked for "admin" by name: an
 * admin's VPN app session must not be able to manage anything.
 */
class EnsureAdminApp
{
    public const ABILITY = 'admin';

    public function handle(Request $request, Closure $next): Response
    {
        $user = $request->user();
        $abilities = $user?->currentAccessToken()?->abilities ?? [];

        abort_unless(
            $user?->is_admin === true && ($user->status ?? 'active') === 'active' && in_array(self::ABILITY, $abilities, true),
            403,
            'Admins only.',
        );

        // The shared management actions record who did it.
        $request->merge(['actor' => (string) $user->id]);

        return $next($request);
    }
}
