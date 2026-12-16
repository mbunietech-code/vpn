<?php

namespace App\Console\Commands;

use App\Models\User;
use Filament\Auth\Notifications\ResetPassword;
use Filament\Facades\Filament;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\Password;
use Illuminate\Support\Str;

/** Give (or take back) payment-agent access; the agent sets their own password by email. */
class SetPaymentAgent extends Command
{
    protected $signature = 'mvpn:agent {email} {--name= : Name if the account is created} {--remove : Take the access away}';

    protected $description = 'Make a user a payment agent (approves payments at /agent) and email a password link';

    public function handle(): int
    {
        $email = strtolower(trim((string) $this->argument('email')));
        if (! filter_var($email, FILTER_VALIDATE_EMAIL)) {
            $this->error('Not an email address.');

            return self::FAILURE;
        }

        if ($this->option('remove')) {
            $done = User::where('email', $email)->update(['is_agent' => false]);
            $this->info($done ? "Agent access removed: {$email}" : "No such user: {$email}");

            return $done ? self::SUCCESS : self::FAILURE;
        }

        $user = User::firstOrNew(['email' => $email]);
        if (! $user->exists) {
            // Unknown to everyone, including us: replaced through the email link.
            $user->forceFill(['password' => Str::password(48), 'email_verified_at' => now(), 'status' => 'active']);
        } elseif (blank($user->password)) {
            $user->forceFill(['password' => Str::password(48)]);
        }
        $user->forceFill(['name' => $user->name ?: $this->option('name'), 'is_agent' => true])->save();

        $panel = Filament::getPanel('agent');
        $status = Password::broker($panel->getAuthPasswordBroker())->sendResetLink(
            ['email' => $email],
            function (User $u, string $token) use ($panel) {
                $notification = app(ResetPassword::class, ['token' => $token]);
                $notification->url = $panel->getResetPasswordUrl($token, $u);
                $u->notify($notification);
            },
        );

        $this->info("Payment agent: {$email}");
        $this->line($status === Password::RESET_LINK_SENT ? 'Password link sent.' : "No email sent: {$status}");

        return self::SUCCESS;
    }
}
