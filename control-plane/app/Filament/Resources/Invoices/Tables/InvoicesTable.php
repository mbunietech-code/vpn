<?php

namespace App\Filament\Resources\Invoices\Tables;

use App\Models\Invoice;
use App\Services\ManualPaymentService;
use Filament\Actions\Action;
use Filament\Actions\ActionGroup;
use Filament\Actions\BulkAction;
use Filament\Actions\BulkActionGroup;
use Filament\Actions\ViewAction;
use Filament\Forms\Components\Textarea;
use Filament\Notifications\Notification;
use Filament\Tables\Columns\TextColumn;
use Filament\Tables\Filters\SelectFilter;
use Filament\Tables\Table;
use Illuminate\Database\Eloquent\Collection;

/**
 * Fits the screen on phones and desktops without sideways scrolling:
 * related facts share a column (as a description) and the row actions
 * live in one menu.
 */
class InvoicesTable
{
    public static function amount(Invoice $r): string
    {
        return \App\Services\RevenueSummary::money((int) $r->amount_cents, (string) $r->currency);
    }

    public static function configure(Table $table): Table
    {
        return $table
            ->defaultSort('created_at', 'desc')
            ->columns([
                TextColumn::make('user.email')
                    ->label('Customer')
                    // VIP guests have no email: show their name ("VIP · Event · #3").
                    ->default(fn (Invoice $record) => $record->user?->label())
                    ->searchable()
                    // Phones: amount + plan under the customer (those columns are hidden there).
                    ->description(fn (Invoice $r) => self::amount($r).' · '.$r->plan_code),
                TextColumn::make('amount_cents')->visibleFrom('md')
                    ->label('Amount')
                    ->formatStateUsing(fn ($state, Invoice $r) => self::amount($r))
                    ->description(fn (Invoice $r) => $r->plan_code)
                    ->sortable(),
                TextColumn::make('provider')->visibleFrom('lg')
                    ->label('Method')
                    ->badge()
                    ->color(fn ($state) => $state === 'manual' ? 'warning' : 'gray')
                    ->description(fn (Invoice $r) => $r->payment_method),
                TextColumn::make('status')
                    ->badge()
                    ->formatStateUsing(fn ($state) => str_replace('_', ' ', $state))
                    ->color(fn ($state) => match ($state) {
                        'paid' => 'success',
                        'pending_review' => 'warning',
                        'pending' => 'gray',
                        'refunded' => 'info',
                        default => 'danger',
                    })
                    ->description(fn (Invoice $r) => $r->reviewed_by === 'auto' && $r->status === 'paid'
                        ? 'auto-approved: check proof'
                        : ($r->proof_path ? 'proof uploaded' : null)),
                TextColumn::make('created_at')->visibleFrom('md')
                    ->label('Date')
                    ->since()
                    ->description(fn (Invoice $r) => $r->paid_at ? 'paid '.$r->paid_at->format('d M H:i') : null)
                    ->sortable(),
            ])
            ->filters([
                SelectFilter::make('status')->options([
                    'pending_review' => 'Pending review',
                    'pending' => 'Pending',
                    'paid' => 'Paid',
                    'failed' => 'Failed',
                    'refunded' => 'Refunded',
                ]),
                SelectFilter::make('provider')->label('Method')->options([
                    'manual' => 'Manual', 'clickpesa' => 'ClickPesa', 'eduhub' => 'MbunieHub',
                    'admin' => 'Admin grant', 'stripe' => 'Stripe', 'cryptomus' => 'Cryptomus',
                ]),
            ])
            ->recordActions([
                ActionGroup::make([
                    Action::make('viewProof')
                        ->label('View proof')
                        ->icon('heroicon-o-photo')
                        ->visible(fn (Invoice $r) => (bool) $r->proof_path)
                        ->modalContent(fn (Invoice $r) => view('filament.invoice-proof', [
                            'url' => route('admin.invoice.proof', $r),
                            'note' => $r->meta['user_note'] ?? null,
                        ]))
                        ->modalSubmitAction(false),

                    Action::make('approve')
                        ->label('Approve')
                        ->icon('heroicon-o-check-circle')
                        ->color('success')
                        ->requiresConfirmation()
                        // A manual payment needs the customer's proof first.
                        ->visible(fn (Invoice $r) => in_array($r->status, ['pending', 'pending_review'], true)
                            && ($r->provider !== 'manual' || $r->proof_path))
                        ->schema([
                            Textarea::make('note')->label('Note (optional)')->rows(2),
                        ])
                        ->action(function (Invoice $r, array $data) {
                            app(ManualPaymentService::class)->approve(
                                $r, 'admin:'.auth()->id(), $data['note'] ?? null);
                            Notification::make()->success()
                                ->title('Approved — subscription activated')->send();
                        }),

                    Action::make('reject')
                        ->label('Reject')
                        ->icon('heroicon-o-x-circle')
                        ->color('danger')
                        // A paid screenshot can turn out fake: rejecting it takes the days back.
                        ->visible(fn (Invoice $r) => in_array($r->status, ['pending', 'pending_review'], true)
                            || ($r->status === 'paid' && $r->provider === 'manual' && $r->proof_path))
                        ->modalDescription(fn (Invoice $r) => $r->status === 'paid'
                            ? 'This payment is approved: the VPN time it gave will be taken back.'
                            : null)
                        ->schema([
                            Textarea::make('reason')->label('Reason')->required()->rows(2),
                        ])
                        ->action(function (Invoice $r, array $data) {
                            app(ManualPaymentService::class)->reject(
                                $r, 'admin:'.auth()->id(), $data['reason']);
                            Notification::make()->warning()->title('Rejected')->send();
                        }),

                    ViewAction::make(),

                    Action::make('delete')
                        ->label('Delete')
                        ->icon('heroicon-m-trash')
                        ->color('danger')
                        ->requiresConfirmation()
                        ->modalHeading('Delete this payment?')
                        ->modalDescription(fn (Invoice $r) => ($r->status === 'paid'
                            ? "It is a paid payment: it disappears from revenue and the customer's history. The VPN days already given stay. "
                            : '').'The screenshot is deleted too. This cannot be undone.')
                        ->modalSubmitActionLabel('Delete')
                        ->action(function (Invoice $r) {
                            app(ManualPaymentService::class)->delete($r, 'admin:'.auth()->id());
                            Notification::make()->success()->title('Payment deleted')->send();
                        }),
                ]),
            ])
            ->toolbarActions([
                BulkActionGroup::make([
                    BulkAction::make('delete')
                        ->label('Delete selected')
                        ->icon('heroicon-m-trash')
                        ->color('danger')
                        ->requiresConfirmation()
                        ->modalHeading('Delete the selected payments?')
                        ->modalDescription('Paid ones disappear from revenue and history; VPN days already given stay. Screenshots are deleted too. This cannot be undone.')
                        ->deselectRecordsAfterCompletion()
                        ->action(function (Collection $records) {
                            $records->each(fn (Invoice $i) => app(ManualPaymentService::class)->delete($i, 'admin:'.auth()->id()));
                            Notification::make()->success()->title('Deleted '.$records->count().' payment(s)')->send();
                        }),
                ]),
            ]);
    }
}
