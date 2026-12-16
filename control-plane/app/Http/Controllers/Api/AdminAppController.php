<?php

namespace App\Http\Controllers\Api;

use App\Http\Middleware\EnsureAdminApp;
use App\Models\AuditLog;
use App\Models\User;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\RateLimiter;

/**
 * The Mbunie Admin phone app. Same management actions as the EduHub admin
 * (PartnerAdminController), signed in with the admin panel's email and
 * password instead of a server signature.
 */
class AdminAppController extends PartnerAdminController
{
    private const TOKEN_DAYS = 90;

    public function login(Request $request): JsonResponse
    {
        $data = $request->validate([
            'email' => ['required', 'email', 'max:190'],
            'password' => ['required', 'string', 'max:200'],
            'device_name' => ['nullable', 'string', 'max:80'],
        ]);

        // The route limits one address; this limits guessing at one account
        // from many (the visitor IP behind a proxy can't be trusted alone).
        $email = strtolower(trim($data['email']));
        $guesses = 'admin-app-login:'.sha1($email);
        abort_if(RateLimiter::tooManyAttempts($guesses, 10), 429, 'Too many attempts. Try again later.');

        $user = User::where('email', $email)->first();
        $ok = $user && $user->is_admin && ($user->status ?? 'active') === 'active'
            && filled($user->password) && Hash::check($data['password'], $user->password);
        if (! $ok) {
            RateLimiter::hit($guesses, 900);
            // One answer for every failure: don't tell who is an admin.
            abort(422, 'Wrong email or password, or not an admin account.');
        }
        RateLimiter::clear($guesses);

        $token = $user->createToken(
            'admin-app: '.($data['device_name'] ?? 'phone'),
            [EnsureAdminApp::ABILITY],
            now()->addDays(self::TOKEN_DAYS),
        )->plainTextToken;

        AuditLog::create([
            'actor' => "admin:{$user->id}",
            'action' => 'admin_app.login',
            'target' => "user:{$user->id}",
            'meta' => ['device' => $data['device_name'] ?? null],
            'ip' => $request->ip(),
        ]);

        return response()->json(['token' => $token, 'admin' => ['name' => $user->name, 'email' => $user->email]]);
    }

    public function logout(Request $request): JsonResponse
    {
        $request->user()->currentAccessToken()->delete();

        return response()->json(['ok' => true]);
    }

    protected function actor(array $data): string
    {
        return 'admin:'.auth()->id();
    }
}
