<?php

namespace Tests\Feature;

use App\Models\Invoice;
use App\Models\Node;
use App\Models\PaymentMethod;
use App\Models\Plan;
use App\Models\User;
use App\Services\ManualPaymentService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class ManualPaymentTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(\Database\Seeders\MvpnSeeder::class);
        Node::create([
            'name' => 'Tokyo 1', 'region' => 'tk', 'public_host' => 'n1.mbuniehub.com',
            'api_base' => 'https://x', 'api_secret' => Str::random(40),
            'reality_pubkey' => 'PBK', 'reality_short_id' => 'sid',
            'reality_sni' => 'www.apple.com', 'hysteria_port_range' => '20000-30000',
            'hysteria_cert_sha256' => 'AA', 'status' => 'online',
        ]);
    }

    public function test_full_manual_flow_ends_in_active_subscription(): void
    {
        Storage::fake('local');
        PaymentMethod::create(['type' => 'alipay', 'label' => 'Alipay ¥', 'currency' => 'cny', 'is_active' => true]);

        $user = User::factory()->create(['email' => 'buyer@example.com']);
        Sanctum::actingAs($user);

        $this->getJson('/api/payment-methods')
            ->assertOk()->assertJsonCount(1, 'methods');

        $create = $this->postJson('/api/checkout/manual', [
            'plan' => 'm1', 'currency' => 'cny',
        ])->assertOk();

        $invoiceId = $create->json('invoice_id');

        $this->postJson("/api/invoices/{$invoiceId}/proof", [
            'proof' => UploadedFile::fake()->image('receipt.jpg'),
            'note' => 'nimelipa 28',
        ])->assertOk()->assertJsonPath('status', 'submitted');

        $this->getJson('/api/subscription')
            ->assertJsonPath('status', 'pending')
            ->assertJsonPath('pending_invoice.status', 'pending_review')
            ->assertJsonPath('pending_invoice.proof_uploaded', true);

        // admin approves
        app(ManualPaymentService::class)->approve(Invoice::find($invoiceId), 'admin:1');

        $this->getJson('/api/subscription')
            ->assertJsonPath('status', 'active')
            ->assertJsonStructure(['sub_url']);

        $this->assertSame(3, $user->fresh()->activeSubscription()->peers()->where('status', 'active')->count());
    }

    private function manualInvoice(User $user, array $attrs = []): Invoice
    {
        return Invoice::create($attrs + [
            'user_id' => $user->id, 'plan_code' => 'm3', 'provider' => 'manual', 'payment_method' => 'Alipay',
            'currency' => 'cny', 'amount_cents' => 6000, 'status' => 'pending',
            'idempotency_key' => (string) Str::uuid(), 'expires_at' => now()->addDays(2),
        ]);
    }

    public function test_manual_checkout_starts_without_proof_and_is_reused_on_repeat(): void
    {
        $user = User::factory()->create();
        Sanctum::actingAs($user);

        $first = $this->postJson('/api/checkout/manual', ['plan' => 'm3', 'currency' => 'cny'])->assertOk()->json('invoice_id');
        $second = $this->postJson('/api/checkout/manual', ['plan' => 'm3', 'currency' => 'cny'])->assertOk()->json('invoice_id');
        $third = $this->postJson('/api/checkout/manual', ['plan' => 'm3', 'currency' => 'cny'])->assertOk()->json('invoice_id');

        // Pressing "pay" three times must not make three invoices.
        $this->assertSame($first, $second);
        $this->assertSame($first, $third);
        $this->assertSame(1, Invoice::where('user_id', $user->id)->count());
        // No proof yet, so it is only waiting - not up for review.
        $this->assertSame('pending', Invoice::find($first)->status);
    }

    public function test_manual_payment_cannot_be_approved_without_proof(): void
    {
        $user = User::factory()->create();
        $invoice = $this->manualInvoice($user);

        $this->expectException(\App\Exceptions\ProofRequiredException::class);
        try {
            app(ManualPaymentService::class)->approve($invoice, 'admin:1');
        } finally {
            $this->assertNotSame('paid', $invoice->fresh()->status);
            $this->assertNull($user->activeSubscription());
        }
    }

    public function test_manual_payment_with_proof_is_approved_and_automatic_needs_none(): void
    {
        $user = User::factory()->create();
        $withProof = $this->manualInvoice($user, ['status' => 'pending_review', 'proof_path' => 'proofs/x.jpg']);
        app(ManualPaymentService::class)->approve($withProof, 'admin:1');
        $this->assertSame('paid', $withProof->fresh()->status);

        // Automatic providers (webhook-confirmed) never carry a screenshot.
        $other = User::factory()->create();
        $auto = $this->manualInvoice($other, ['provider' => 'clickpesa', 'payment_method' => 'mobile']);
        app(ManualPaymentService::class)->approve($auto, 'system');
        $this->assertSame('paid', $auto->fresh()->status);
    }

    public function test_admin_menu_hides_approve_until_proof_is_in(): void
    {
        $this->actingAs(User::factory()->create(['is_admin' => true]));
        $user = User::factory()->create();
        $noProof = $this->manualInvoice($user);

        \Livewire\Livewire::test(\App\Filament\Resources\Invoices\Pages\ListInvoices::class)
            ->assertTableActionHidden('approve', $noProof);

        $noProof->update(['status' => 'pending_review', 'proof_path' => 'proofs/y.jpg']);

        \Livewire\Livewire::test(\App\Filament\Resources\Invoices\Pages\ListInvoices::class)
            ->assertTableActionVisible('approve', $noProof);
    }
}
