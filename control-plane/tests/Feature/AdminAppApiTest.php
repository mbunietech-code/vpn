<?php

namespace Tests\Feature;

use App\Models\AuditLog;
use App\Models\Invoice;
use App\Models\Subscription;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Str;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

class AdminAppApiTest extends TestCase
{
    use RefreshDatabase;

    private User $admin;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(\Database\Seeders\MvpnSeeder::class);
        $this->admin = User::factory()->create(['email' => 'boss@example.com', 'password' => 'a-long-password-1']);
        $this->admin->forceFill(['is_admin' => true, 'status' => 'active'])->save();
    }

    private function token(): string
    {
        return $this->postJson('/api/admin/login', ['email' => 'boss@example.com', 'password' => 'a-long-password-1'])
            ->assertOk()->json('token');
    }

    /** Each call as a fresh request: the guard must not remember the last one. */
    private function as(string $token): static
    {
        $this->app['auth']->forgetGuards();

        return $this->withToken($token);
    }

    public function test_only_an_active_admin_with_the_right_password_signs_in(): void
    {
        User::factory()->create(['email' => 'joe@example.com', 'password' => 'a-long-password-1']);

        $this->postJson('/api/admin/login', ['email' => 'joe@example.com', 'password' => 'a-long-password-1'])->assertStatus(422);
        $this->postJson('/api/admin/login', ['email' => 'boss@example.com', 'password' => 'wrong-password'])->assertStatus(422);
        $this->token();

        $this->admin->forceFill(['status' => 'suspended'])->save();
        $this->postJson('/api/admin/login', ['email' => 'boss@example.com', 'password' => 'a-long-password-1'])->assertStatus(422);
    }

    public function test_guessing_one_account_is_stopped_even_from_many_addresses(): void
    {
        foreach (range(1, 10) as $i) {
            $this->withServerVariables(['REMOTE_ADDR' => "10.0.0.$i"])
                ->postJson('/api/admin/login', ['email' => 'boss@example.com', 'password' => 'wrong'])->assertStatus(422);
        }
        $this->withServerVariables(['REMOTE_ADDR' => '10.0.1.1'])
            ->postJson('/api/admin/login', ['email' => 'boss@example.com', 'password' => 'a-long-password-1'])->assertStatus(429);
    }

    public function test_admins_get_the_newest_app_and_nobody_else(): void
    {
        Storage::fake('local');
        $this->getJson('/api/admin/app')->assertStatus(401);
        $this->getJson('/api/admin/app/apk')->assertStatus(401);

        $token = $this->postJson('/api/admin/login', ['email' => 'boss@example.com', 'password' => 'a-long-password-1'])->json('token');
        $this->as($token)->getJson('/api/admin/app')->assertOk()->assertJson(['build' => 0]);
        $this->as($token)->getJson('/api/admin/app/apk')->assertStatus(404);

        Storage::disk('local')->put('admin-app/app-5.apk', 'apk-bytes');
        Storage::disk('local')->put('admin-app/latest.json', json_encode(
            ['version' => '1.3.0', 'build' => 5, 'file' => 'app-5.apk', 'sha256' => 'abc']));
        $this->as($token)->getJson('/api/admin/app')->assertOk()->assertJson(['build' => 5, 'version' => '1.3.0']);
        $this->as($token)->get('/api/admin/app/apk')->assertOk()->assertDownload('mbunie-admin.apk');
    }

    public function test_the_admin_api_refuses_everyone_else(): void
    {
        $this->getJson('/api/admin/stats')->assertUnauthorized();

        // A customer, and an admin's own VPN app session ("*" ability).
        $customer = User::factory()->create()->createToken('mvpn-app')->plainTextToken;
        $vpnApp = $this->admin->createToken('mvpn-app')->plainTextToken;
        $this->as($customer)->getJson('/api/admin/stats')->assertForbidden();
        $this->as($vpnApp)->getJson('/api/admin/customers')->assertForbidden();

        // An admin who is later demoted loses access with the same token.
        $token = $this->token();
        $this->as($token)->getJson('/api/admin/stats')->assertOk();
        $this->admin->forceFill(['is_admin' => false])->save();
        $this->as($token)->getJson('/api/admin/stats')->assertForbidden();
    }

    public function test_admin_cuts_off_and_allows_a_customer_and_is_named(): void
    {
        $u = User::factory()->create(['email' => 'c@example.com']);
        $sub = Subscription::create([
            'user_id' => $u->id, 'plan_code' => 'm1', 'status' => 'active', 'max_devices' => 1,
            'started_at' => now(), 'expires_at' => now()->addDays(10), 'sub_token' => Str::random(48),
        ]);
        $token = $this->token();

        $this->as($token)->getJson('/api/admin/customers?q=c@example')->assertOk()->assertJsonPath('data.0.email', 'c@example.com');
        $this->as($token)->postJson("/api/admin/customers/{$u->id}/status", ['status' => 'suspended'])->assertOk();
        $this->assertSame('suspended', $sub->refresh()->status);
        $this->as($token)->postJson("/api/admin/customers/{$u->id}/status", ['status' => 'active'])->assertOk();
        $this->assertSame('active', $sub->refresh()->status);
        $this->as($token)->postJson("/api/admin/subscriptions/{$sub->id}/extend", ['days' => 5])->assertOk();

        $this->assertDatabaseHas('audit_logs', ['action' => 'user.suspended', 'actor' => "admin:{$this->admin->id}"]);
        $this->assertSame(0, AuditLog::where('actor', 'like', 'eduhub:%')->count());
    }

    public function test_admin_approves_a_payment_only_with_proof(): void
    {
        $u = User::factory()->create();
        $invoice = Invoice::create([
            'user_id' => $u->id, 'plan_code' => 'm1', 'provider' => 'manual', 'currency' => 'cny',
            'amount_cents' => 1000, 'status' => 'pending', 'idempotency_key' => (string) Str::uuid(), 'expires_at' => now()->addDay(),
        ]);
        $token = $this->token();

        $this->as($token)->postJson("/api/admin/invoices/{$invoice->id}/approve")->assertStatus(422);
        $invoice->update(['proof_path' => 'proofs/a.jpg', 'status' => 'pending_review']);
        $this->as($token)->postJson("/api/admin/invoices/{$invoice->id}/approve")->assertOk();
        $this->assertSame('admin:'.$this->admin->id, $invoice->refresh()->reviewed_by);
    }

    public function test_sign_out_ends_the_token(): void
    {
        $token = $this->token();

        $this->as($token)->postJson('/api/admin/logout')->assertOk();
        $this->as($token)->getJson('/api/admin/stats')->assertUnauthorized();
    }
}
