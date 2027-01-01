<?php

namespace Tests\Feature;

use App\Models\Invoice;
use App\Models\Node;
use App\Models\User;
use App\Services\ManualPaymentService;
use App\Services\ProvisioningService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Str;
use Tests\TestCase;

class PlanStackingTest extends TestCase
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
        $this->freezeSecond();
    }

    private function invoice(User $user, string $plan): Invoice
    {
        return Invoice::create([
            'user_id' => $user->id, 'plan_code' => $plan, 'idempotency_key' => (string) Str::uuid(), 'amount_cents' => 1000,
            'currency' => 'cny', 'provider' => 'manual', 'status' => 'paid', 'paid_at' => now(),
        ]);
    }

    private function buy(User $user, string $plan)
    {
        return app(ProvisioningService::class)->fulfill($this->invoice($user, $plan));
    }

    public function test_another_plan_starts_when_the_current_one_ends(): void
    {
        $user = User::factory()->create();

        $this->buy($user, 'm1');
        $quarter = $this->buy($user, 'm3');

        $this->assertEquals(now()->addDays(120), $quarter->expires_at);
        $this->assertEquals(now()->addDays(150), $this->buy($user, 'm1')->expires_at);
    }

    public function test_an_expired_plan_adds_nothing(): void
    {
        $user = User::factory()->create();
        $this->buy($user, 'm1');

        $this->travel(40)->days();

        $this->assertEquals(now()->addDays(90), $this->buy($user, 'm3')->expires_at);
    }

    public function test_rejecting_the_second_payment_ends_only_what_it_gave(): void
    {
        $user = User::factory()->create();
        $month = $this->buy($user, 'm1');
        $invoice = $this->invoice($user, 'm3');
        $quarter = app(ProvisioningService::class)->fulfill($invoice);

        app(ManualPaymentService::class)->reject($invoice->refresh(), 'admin:1', 'fake');

        $this->assertSame('expired', $quarter->refresh()->status);
        $this->assertSame('active', $month->refresh()->status);
        $this->assertEquals(now()->addDays(30), $month->expires_at);
    }
}
