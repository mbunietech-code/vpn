<?php

namespace Tests\Feature;

use App\Mail\PaymentProofMail;
use App\Models\Invoice;
use App\Models\Node;
use App\Models\User;
use App\Services\ManualPaymentService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Mail;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class AutoApproveProofTest extends TestCase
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
            'status' => 'online', 'capacity' => 100,
        ]);
        Storage::fake();
        Mail::fake();
        config([
            'services.mvpn.auto_approve_proofs' => true,
            'services.mvpn.payment_alert_emails' => 'boss@example.com',
            'services.brevo.key' => null,
        ]);
    }

    private function pay(User $user, int $size = 20): Invoice
    {
        Sanctum::actingAs($user);
        $id = $this->postJson('/api/checkout/manual', [
            'plan' => 'm1', 'currency' => 'cny',
        ])->assertOk()->json('invoice_id');

        $this->postJson("/api/invoices/{$id}/proof", [
            'proof' => UploadedFile::fake()->image('receipt.png', $size, $size),
        ])->assertOk();

        return Invoice::findOrFail($id);
    }

    public function test_screenshot_switches_the_vpn_on_and_tells_the_admin(): void
    {
        $user = User::factory()->create();
        $invoice = $this->pay($user);

        $this->assertSame('paid', $invoice->status);
        $this->assertSame('auto', $invoice->reviewed_by);
        $this->assertSame('active', $user->subscriptions()->sole()->status);
        Mail::assertSent(PaymentProofMail::class, fn (PaymentProofMail $m) => $m->autoApproved && $m->hasTo('boss@example.com'));
        $this->assertStringContainsString("#{$invoice->id}", (new PaymentProofMail($invoice, null, true))->render());
    }

    public function test_rejecting_a_fake_takes_the_access_back(): void
    {
        $user = User::factory()->create();
        $invoice = $this->pay($user);

        app(ManualPaymentService::class)->reject($invoice, 'admin:1', 'fake screenshot');

        $sub = $user->subscriptions()->sole();
        $this->assertSame('failed', $invoice->fresh()->status);
        $this->assertSame('expired', $sub->status);
        $this->assertFalse($sub->expires_at->isFuture());
        $this->assertSame(0, $sub->peers()->where('status', 'active')->count());

        // After a fake, the next screenshot waits for a person.
        $this->assertSame('pending_review', $this->pay($user, 40)->status);
    }

    public function test_rejecting_a_fake_keeps_time_paid_for_earlier(): void
    {
        $user = User::factory()->create();
        $this->pay($user, 20);
        $paidUntil = $user->subscriptions()->sole()->expires_at;
        $second = $this->pay($user, 30);

        app(ManualPaymentService::class)->reject($second, 'admin:1', 'fake');

        $sub = $user->subscriptions()->sole();
        $this->assertSame('active', $sub->status);
        $this->assertSame($paidUntil->timestamp, $sub->expires_at->timestamp);
    }

    public function test_a_screenshot_used_before_waits_for_a_person(): void
    {
        $this->pay(User::factory()->create(), 25);
        $copy = $this->pay(User::factory()->create(), 25);

        $this->assertSame('pending_review', $copy->status);
    }

    public function test_switched_off_everything_waits(): void
    {
        config(['services.mvpn.auto_approve_proofs' => false]);

        $this->assertSame('pending_review', $this->pay(User::factory()->create())->status);
    }
}
