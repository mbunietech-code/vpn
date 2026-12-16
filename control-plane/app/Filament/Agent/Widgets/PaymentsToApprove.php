<?php

namespace App\Filament\Agent\Widgets;

use App\Filament\Widgets\PendingApprovals;
use App\Models\Invoice;
use App\Services\ManualPaymentService;
use Filament\Actions\Action;
use Filament\Notifications\Notification;
use Filament\Tables\Table;

/**
 * The only thing a payment agent sees: the same queue the admin has, with
 * "View proof" and "Approve" and nothing else.
 */
class PaymentsToApprove extends PendingApprovals
{
    /** Stays on screen when the queue is empty. */
    public static function canView(): bool
    {
        return true;
    }

    public function table(Table $table): Table
    {
        return parent::table($table)
            ->emptyStateHeading('No payments waiting')
            ->emptyStateDescription('New ones appear here by themselves.');
    }

    protected function rowActions(): array
    {
        return [
                Action::make('proof')
                    ->label('View proof')
                    ->icon('heroicon-m-photo')
                    ->color('gray')
                    ->visible(fn (Invoice $r) => (bool) $r->proof_path)
                    ->modalContent(fn (Invoice $r) => view('filament.invoice-proof', [
                        'url' => route('admin.invoice.proof', $r),
                        'note' => $r->meta['user_note'] ?? null,
                    ]))
                    ->modalSubmitAction(false),

                Action::make('approve')
                    ->label('Approve')
                    ->icon('heroicon-m-check-circle')
                    ->color('success')
                    ->requiresConfirmation()
                    // Never their own payment.
                    ->visible(fn (Invoice $r) => $r->user_id !== auth()->id())
                    ->action(function (Invoice $r) {
                        app(ManualPaymentService::class)->approve($r, 'agent:'.auth()->id());
                        Notification::make()->success()->title('Subscription activated')->send();
                    }),
        ];
    }
}
