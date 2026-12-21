<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Invoice;
use App\Models\PaymentMethod;
use App\Models\Plan;
use App\Payments\PaymentManager;
use App\Services\ManualPaymentService;
use App\Services\PaymentAlerts;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Str;

/**
 * v1 manual payment flow:
 *   1. GET  /api/payment-methods          → QR codes + instructions
 *   2. POST /api/checkout {provider:manual}→ creates a 'pending' invoice (waiting for proof)
 *   3. POST /api/invoices/{id}/proof       → user uploads payment screenshot
 *   4. admin approves in the panel         → ProvisionSubscriptionJob runs
 */
class PaymentController extends Controller
{
    public function methods(Request $request, PaymentManager $payments): JsonResponse
    {
        $methods = PaymentMethod::where('is_active', true)
            ->orderBy('sort')
            ->get()
            ->map(fn (PaymentMethod $m) => [
                'id' => $m->id,
                'type' => $m->type,
                'label' => $m->label,
                'currency' => $m->currency,
                'qr_url' => $m->qrUrl(),
                'account_ref' => $m->account_ref,
                'instructions' => $m->instructions,
            ]);

        // Instant (hosted-checkout) providers that have credentials set.
        $instant = collect($payments->available())->map(fn ($p) => [
            'provider' => $p,
            'label' => PaymentManager::LABELS[$p] ?? $p,
            // null = user picks usd/cny
            'currency' => $p === 'pesapal' ? PaymentManager::currencyFor($p) : PaymentManager::CURRENCY[$p],
        ])->values();

        return response()->json([
            'methods' => $methods,
            'instant' => $instant,
        ]);
    }

    public function createManualInvoice(Request $request): JsonResponse
    {
        $data = $request->validate([
            'plan' => ['required', 'string', 'exists:plans,code'],
            'currency' => ['required', 'string', 'in:usd,cny'],
            'method_id' => ['nullable', 'integer', 'exists:payment_methods,id'],
        ]);

        $plan = Plan::where('code', $data['plan'])->where('is_active', true)->where('is_trial', false)->firstOrFail();
        $method = isset($data['method_id']) ? PaymentMethod::find($data['method_id']) : null;

        // Pressing "pay" again must not stack invoices: reuse the one still
        // open for this plan, so a customer can never have two to be approved.
        $invoice = Invoice::where('user_id', $request->user()->id)
            ->where('provider', 'manual')
            ->where('plan_code', $plan->code)
            ->where('currency', $data['currency'])
            ->whereIn('status', ['pending', 'pending_review'])
            ->where('expires_at', '>', now())
            ->latest()->first();

        if ($invoice) {
            $invoice->update([
                'payment_method' => $method?->label ?? $invoice->payment_method,
                'amount_cents' => $plan->priceCents($data['currency']),
                'expires_at' => now()->addDays(2),
            ]);
        } else {
            // 'pending' = waiting for the customer's proof; it becomes
            // 'pending_review' only when the screenshot is uploaded.
            $invoice = Invoice::create([
                'user_id' => $request->user()->id,
                'plan_code' => $plan->code,
                'provider' => 'manual',
                'payment_method' => $method?->label,
                'currency' => $data['currency'],
                'amount_cents' => $plan->priceCents($data['currency']),
                'status' => 'pending',
                'idempotency_key' => (string) Str::uuid(),
                'expires_at' => now()->addDays(2),
            ]);
        }

        return response()->json([
            'invoice_id' => $invoice->id,
            'amount' => $invoice->amount_cents,
            'currency' => $invoice->currency,
            'upload_url' => url("/api/invoices/{$invoice->id}/proof"),
        ]);
    }

    public function uploadProof(Request $request, Invoice $invoice): JsonResponse
    {
        abort_unless($invoice->user_id === $request->user()->id, 403);
        abort_unless(in_array($invoice->status, ['pending', 'pending_review'], true), 409,
            'Invoice already processed.');

        $request->validate([
            'proof' => ['required', 'image', 'max:8192'], // 8 MB
            'note' => ['nullable', 'string', 'max:300'],
        ]);

        $path = $request->file('proof')->store("proofs/{$invoice->id}");

        $invoice->update([
            'proof_path' => $path,
            'status' => 'pending_review',
            'meta' => array_merge($invoice->meta ?? [], [
                'user_note' => $request->string('note')->toString(),
                'proof_uploaded_at' => now()->toIso8601String(),
            ]),
        ]);

        $auto = app(ManualPaymentService::class)->autoApprove($invoice->refresh());
        app(PaymentAlerts::class)->proofUploaded($invoice->refresh(), $auto);

        return response()->json(['status' => 'submitted']);
    }
}
