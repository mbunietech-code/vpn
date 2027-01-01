<?php

namespace App\Services;

use App\Exceptions\ProofRequiredException;
use App\Jobs\ProvisionSubscriptionJob;
use App\Models\AuditLog;
use App\Models\Invoice;
use App\Models\Peer;
use App\Models\Subscription;
use App\Models\VipPass;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;
use Throwable;
use Illuminate\Support\Facades\Storage;

class ManualPaymentService
{
    public function approve(Invoice $invoice, string $actor, ?string $note = null): void
    {
        if ($invoice->status === 'paid') {
            return;
        }

        // Manual payments are only ever approved against evidence. Automatic
        // providers (webhooks) never go through here without their own proof.
        if ($invoice->provider === 'manual' && ! $invoice->proof_path) {
            throw new ProofRequiredException;
        }

        $invoice->update([
            'status' => 'paid',
            'paid_at' => now(),
            'reviewed_at' => now(),
            'reviewed_by' => $actor,
            'review_note' => $note,
        ]);

        ProvisionSubscriptionJob::dispatchSync($invoice->id);

        AuditLog::create([
            'actor' => $actor,
            'action' => 'invoice.approved',
            'target' => "invoice:{$invoice->id}",
            'meta' => ['plan' => $invoice->plan_code, 'amount' => $invoice->amount_cents],
        ]);
    }

    /**
     * Switch the VPN on as soon as a screenshot arrives, when the admin has
     * asked for that; they check the screenshots later and reject fakes.
     * Left for a person: a screenshot seen before, or a customer who has had
     * a payment rejected.
     */
    public function autoApprove(Invoice $invoice): bool
    {
        if (! config('services.mvpn.auto_approve_proofs')
            || $invoice->provider !== 'manual'
            || $invoice->status !== 'pending_review'
            || ! $invoice->proof_path
            || ($invoice->user?->status ?? 'active') !== 'active') {
            return false;
        }

        $hash = hash('sha256', (string) Storage::get($invoice->proof_path));
        $invoice->update(['meta' => array_merge($invoice->meta ?? [], ['proof_sha256' => $hash])]);

        $seenBefore = Invoice::whereKeyNot($invoice->getKey())->where('meta->proof_sha256', $hash)->exists();
        $rejectedBefore = Invoice::where('user_id', $invoice->user_id)
            ->where('status', 'failed')->whereNotNull('proof_path')->exists();
        if ($seenBefore || $rejectedBefore) {
            return false;
        }

        try {
            DB::transaction(fn () => $this->approve($invoice, 'auto', 'Approved automatically, not checked yet'));
        } catch (Throwable $e) {
            // The screenshot is safe: it waits in the queue like before.
            Log::error('Auto approval failed', ['invoice' => $invoice->id, 'error' => $e->getMessage()]);
            $invoice->refresh();

            return false;
        }

        return true;
    }

    /** Take back what a paid invoice gave: its days, or its VIP pass. */
    private function revoke(Invoice $invoice, string $actor): void
    {
        if ($pass = VipPass::where('invoice_id', $invoice->id)->first()) {
            app(VipPasses::class)->setBlocked($pass, true, $actor);

            return;
        }

        $sub = $invoice->subscription_id ? Subscription::find($invoice->subscription_id) : null;
        if (! $sub || ! $sub->expires_at) {
            return;
        }

        $expires = $sub->expires_at->copy()->subDays($invoice->plan()?->days ?? 0);
        // A subscription opened by this payment alone, on top of another plan
        // that covers the remaining time, ends now: nothing on it was paid.
        $coveredElsewhere = $expires->isFuture()
            && ! Invoice::whereKeyNot($invoice->getKey())
                ->where('subscription_id', $sub->id)->where('status', 'paid')->exists()
            && Subscription::whereKeyNot($sub->getKey())
                ->where('user_id', $sub->user_id)->where('status', 'active')
                ->where('expires_at', '>=', $expires)->exists();

        if ($expires->isFuture() && ! $coveredElsewhere) {
            // Time paid for by other invoices stays.
            $sub->update(['expires_at' => $expires]);

            return;
        }

        $sub->update(['expires_at' => now(), 'status' => $sub->status === 'suspended' ? 'suspended' : 'expired']);
        $sub->peers()->where('status', 'active')->get()->each(function (Peer $peer) {
            $peer->update(['status' => 'disabled']);
            $peer->node?->bumpPeerVersion();
        });
    }

    /** Delete a payment record (and its screenshot). The subscription is not touched. */
    public function delete(Invoice $invoice, string $actor): void
    {
        AuditLog::create([
            'actor' => $actor,
            'action' => 'invoice.deleted',
            'target' => "invoice:{$invoice->id}",
            'meta' => [
                'user_id' => $invoice->user_id,
                'plan' => $invoice->plan_code,
                'amount' => $invoice->amount_cents,
                'currency' => $invoice->currency,
                'status' => $invoice->status,
                'provider' => $invoice->provider,
            ],
        ]);
        if ($invoice->proof_path) {
            Storage::delete($invoice->proof_path);
        }
        $invoice->delete();
    }

    public function reject(Invoice $invoice, string $actor, string $reason): void
    {
        if ($invoice->status === 'paid') {
            $this->revoke($invoice, $actor);
        }

        $invoice->update([
            'status' => 'failed',
            'reviewed_at' => now(),
            'reviewed_by' => $actor,
            'review_note' => $reason,
        ]);

        AuditLog::create([
            'actor' => $actor,
            'action' => 'invoice.rejected',
            'target' => "invoice:{$invoice->id}",
            'meta' => ['reason' => $reason],
        ]);
    }
}
