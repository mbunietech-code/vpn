<?php

namespace App\Filament\Widgets;

use App\Models\Invoice;
use App\Services\ManualPaymentService;
use App\Services\RevenueSummary;
use Filament\Actions\Action;
use Filament\Forms\Components\Textarea;
use Filament\Notifications\Notification;
use Filament\Tables\Columns\TextColumn;
use Filament\Tables\Table;
use Filament\Widgets\TableWidget;
use Illuminate\Database\Eloquent\Builder;

class PendingApprovals extends TableWidget
{
    protected static bool $isLazy = false;

    protected static ?int $sort = 2;

    protected static ?string $heading = 'Payments awaiting approval';

    protected int|string|array $columnSpan = 'full';

    protected ?string $pollingInterval = '20s';

    /** Open invoices an admin can act on: manual ones only once proof is in. */
    private static function actionable(): \Illuminate\Database\Eloquent\Builder
    {
        return Invoice::query()
            ->whereIn('status', ['pending', 'pending_review'])
            ->where(fn ($q) => $q->where('provider', '!=', 'manual')->orWhereNotNull('proof_path'));
    }

    public static function canView(): bool
    {
        return self::actionable()->exists();
    }

    public function table(Table $table): Table
    {
        return $table
            ->query(
                self::actionable()->latest()
            )
            ->columns([
                // OTP customers often have no name: fall back to email / phone.
                TextColumn::make('customer')
                    ->label('Customer')
                    ->state(fn (Invoice $r) => $r->user?->name ?: ($r->user?->email ?: ($r->user?->phone ?: '#'.$r->user_id)))
                    ->description(fn (Invoice $r) => RevenueSummary::money((int) $r->amount_cents, $r->currency)
                        .' · '.$r->plan_code.($r->payment_method ? ' · '.$r->payment_method : '')),
                TextColumn::make('plan_code')->label('Plan')->badge()->visibleFrom('md'),
                TextColumn::make('payment_method')->label('Method')->placeholder('—')->visibleFrom('lg'),
                TextColumn::make('amount_cents')
                    ->label('Amount')
                    ->visibleFrom('md')
                    ->formatStateUsing(fn ($state, Invoice $r) => RevenueSummary::money((int) $state, $r->currency))
                    ->weight('semibold'),
                TextColumn::make('proof_path')
                    ->label('Proof')
                    ->badge()
                    ->formatStateUsing(fn ($state) => $state ? 'Uploaded' : 'Missing')
                    ->color(fn ($state) => $state ? 'success' : 'gray'),
                TextColumn::make('created_at')->label('Time')->since()->visibleFrom('md'),
            ])
            ->recordActions($this->rowActions())
            ->paginated(false);
    }

    /** What can be done with a waiting payment. Agents get a shorter list. */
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
                ->action(function (Invoice $r) {
                    app(ManualPaymentService::class)->approve($r, 'admin:' . auth()->id());
                    Notification::make()->success()->title('Subscription activated')->send();
                }),

            Action::make('reject')
                ->label('Reject')
                ->icon('heroicon-m-x-circle')
                ->color('danger')
                ->form([Textarea::make('reason')->label('Reason')->required()])
                ->action(function (Invoice $r, array $data) {
                    app(ManualPaymentService::class)->reject($r, 'admin:' . auth()->id(), $data['reason']);
                    Notification::make()->warning()->title('Rejected')->send();
                }),
        ];
    }
}
