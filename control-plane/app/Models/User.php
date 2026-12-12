<?php

namespace App\Models;

use App\Services\SubscriptionAdmin;
use Database\Factories\UserFactory;
use Filament\Models\Contracts\FilamentUser;
use Filament\Panel;
use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Attributes\Hidden;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Foundation\Auth\User as Authenticatable;
use Illuminate\Notifications\Notifiable;
use Laravel\Sanctum\HasApiTokens;

#[Fillable(['name', 'email', 'phone', 'password', 'locale', 'preferred_currency', 'signup_ip'])]
#[Hidden(['password', 'remember_token'])]
class User extends Authenticatable implements FilamentUser
{
    /** @use HasFactory<UserFactory> */
    use HasApiTokens, HasFactory, Notifiable;

    protected function casts(): array
    {
        return [
            'email_verified_at' => 'datetime',
            'phone_verified_at' => 'datetime',
            'password' => 'hashed',
            'is_admin' => 'boolean',
            'is_agent' => 'boolean',
            'eduhub_user_id' => 'integer',
            'trial_started_at' => 'datetime',
        ];
    }

    protected static function booted(): void
    {
        // Admin access turned on/off in the panel: unlimited VPN follows it.
        static::saved(function (User $user) {
            $changed = $user->wasChanged('is_admin') || ($user->wasRecentlyCreated && $user->is_admin);
            if (! $changed) {
                return;
            }
            $admin = app(SubscriptionAdmin::class);
            $user->is_admin ? $admin->ensureAdminAccess($user) : $admin->endAdminAccess($user);
        });
    }

    public function canAccessPanel(Panel $panel): bool
    {
        // A suspended or banned account is locked out of both panels.
        $allowed = $panel->getId() === 'agent'
            ? ($this->is_agent === true || $this->is_admin === true)
            : $this->is_admin === true;

        return $allowed && ($this->status ?? 'active') === 'active';
    }

    /** @return HasMany<Subscription> */
    public function subscriptions(): HasMany
    {
        return $this->hasMany(Subscription::class);
    }

    /** @return HasMany<Invoice> */
    public function invoices(): HasMany
    {
        return $this->hasMany(Invoice::class);
    }

    /** @return HasMany<VipPass> */
    public function vipPasses(): HasMany
    {
        return $this->hasMany(VipPass::class);
    }

    /** A VIP event guest (no email or phone; signs in with a pass code). */
    public function isVipGuest(): bool
    {
        return $this->email === null && $this->phone === null && str_starts_with((string) $this->name, 'VIP · ');
    }

    /** How the admin shows this customer: email, else phone, else name. */
    public function label(): string
    {
        return $this->email ?: ($this->phone ?: ($this->name ?: 'Customer #'.$this->id));
    }

    public function activeSubscription(): ?Subscription
    {
        return $this->subscriptions()
            ->where('status', 'active')
            ->where('expires_at', '>', now())
            ->latest('expires_at')
            ->first();
    }
}
