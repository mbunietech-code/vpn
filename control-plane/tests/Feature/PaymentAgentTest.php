<?php

namespace Tests\Feature;

use App\Filament\Agent\Widgets\PaymentsToApprove;
use App\Models\Invoice;
use App\Models\User;
use App\Services\PaymentAlerts;
use App\Mail\PaymentProofMail;
use Filament\Auth\Notifications\ResetPassword;
use Filament\Facades\Filament;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Mail;
use Illuminate\Support\Facades\Notification;
use Illuminate\Support\Str;
use Livewire\Livewire;
use Tests\TestCase;

class PaymentAgentTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(\Database\Seeders\MvpnSeeder::class);
    }

    private function agent(): User
    {
        $u = User::factory()->create(['email' => 'agent@example.com']);
        $u->forceFill(['is_agent' => true, 'status' => 'active'])->save();

        return $u;
    }

    private function invoice(User $u): Invoice
    {
        return Invoice::create([
            'user_id' => $u->id, 'plan_code' => 'm1', 'provider' => 'manual', 'currency' => 'cny',
            'amount_cents' => 1000, 'status' => 'pending_review', 'proof_path' => 'proofs/x.jpg',
            'idempotency_key' => (string) Str::uuid(), 'expires_at' => now()->addDays(2),
        ]);
    }

    public function test_agent_gets_the_agent_page_but_nothing_of_the_admin_panel(): void
    {
        $this->actingAs($this->agent());

        $this->get('/agent')->assertOk();
        foreach (['/admin', '/admin/users', '/admin/nodes', '/admin/plans', '/admin/payments', '/admin/invoices'] as $url) {
            $this->assertContains($this->get($url)->status(), [403, 404], $url);
        }
    }

    public function test_customers_and_suspended_agents_are_kept_out(): void
    {
        $this->actingAs(User::factory()->create())->get('/agent')->assertForbidden();

        $agent = $this->agent();
        $agent->forceFill(['status' => 'suspended'])->save();
        $this->actingAs($agent)->get('/agent')->assertForbidden();
    }

    public function test_agent_approves_a_payment_and_is_named_in_the_record(): void
    {
        $agent = $this->agent();
        $invoice = $this->invoice(User::factory()->create());
        $this->actingAs($agent);
        Filament::setCurrentPanel(Filament::getPanel('agent'));

        Livewire::test(PaymentsToApprove::class)
            ->assertTableActionDoesNotExist('reject')
            ->callTableAction('approve', $invoice);

        $this->assertSame('paid', $invoice->refresh()->status);
        $this->assertSame('agent:'.$agent->id, $invoice->reviewed_by);
    }

    public function test_agent_cannot_approve_their_own_payment(): void
    {
        $agent = $this->agent();
        $invoice = $this->invoice($agent);
        $this->actingAs($agent);
        Filament::setCurrentPanel(Filament::getPanel('agent'));

        Livewire::test(PaymentsToApprove::class)->assertTableActionHidden('approve', $invoice);
    }

    public function test_command_creates_the_agent_and_emails_a_password_link(): void
    {
        Notification::fake();

        $this->artisan('mvpn:agent', ['email' => 'Nuru@example.com'])->assertSuccessful();

        $user = User::where('email', 'nuru@example.com')->firstOrFail();
        $this->assertTrue($user->is_agent);
        $this->assertFalse((bool) $user->is_admin);
        Notification::assertSentTo($user, ResetPassword::class, fn ($n) => str_contains($n->url, '/agent/'));

        $this->artisan('mvpn:agent', ['email' => 'nuru@example.com', '--remove' => true])->assertSuccessful();
        $this->assertFalse($user->refresh()->is_agent);
    }

    public function test_agents_are_emailed_about_new_proofs_with_a_link_to_their_page(): void
    {
        Mail::fake();
        config(['services.brevo.key' => null]);
        $agent = $this->agent();

        app(PaymentAlerts::class)->proofUploaded($this->invoice(User::factory()->create()));

        Mail::assertSent(PaymentProofMail::class, fn ($m) => $m->hasTo($agent->email) && $m->agentUrl === url('/agent'));
    }
}
