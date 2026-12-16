<?php

namespace App\Providers\Filament;

use App\Filament\Agent\Widgets\PaymentsToApprove;
use Filament\Http\Middleware\Authenticate;
use Filament\Http\Middleware\AuthenticateSession;
use Filament\Http\Middleware\DisableBladeIconComponents;
use Filament\Http\Middleware\DispatchServingFilamentEvent;
use Filament\Pages\Dashboard;
use Filament\Panel;
use Filament\PanelProvider;
use Filament\Support\Colors\Color;
use Illuminate\Cookie\Middleware\AddQueuedCookiesToResponse;
use Illuminate\Cookie\Middleware\EncryptCookies;
use Illuminate\Foundation\Http\Middleware\PreventRequestForgery;
use Illuminate\Routing\Middleware\SubstituteBindings;
use Illuminate\Session\Middleware\StartSession;
use Illuminate\View\Middleware\ShareErrorsFromSession;

/**
 * vpn.mbuniehub.com/agent — for payment agents. A panel of its own, so that
 * nothing added to the admin panel is ever visible to them by accident.
 * Nothing is discovered here: only what is listed below exists.
 */
class AgentPanelProvider extends PanelProvider
{
    public function panel(Panel $panel): Panel
    {
        return $panel
            ->id('agent')
            ->path('agent')
            ->brandName('Mbunie VPN · Payments')
            ->favicon(asset('images/favicon-64.png').'?v=5')
            ->login()
            // Agents choose their own password from an emailed link.
            ->passwordReset()
            ->colors(['primary' => Color::Blue, 'gray' => Color::Slate])
            ->font('Inter')
            ->pages([Dashboard::class])
            ->widgets([PaymentsToApprove::class])
            ->middleware([
                EncryptCookies::class,
                AddQueuedCookiesToResponse::class,
                StartSession::class,
                AuthenticateSession::class,
                ShareErrorsFromSession::class,
                PreventRequestForgery::class,
                SubstituteBindings::class,
                DisableBladeIconComponents::class,
                DispatchServingFilamentEvent::class,
            ])
            ->authMiddleware([
                Authenticate::class,
            ]);
    }
}
