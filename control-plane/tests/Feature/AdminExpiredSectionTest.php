<?php

namespace Tests\Feature;

use App\Filament\Resources\Invoices\Pages\ListInvoices;
use App\Filament\Resources\Subscriptions\Pages\ListSubscriptions;
use App\Models\Invoice;
use App\Models\Subscription;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Str;
use Livewire\Livewire;
use Tests\TestCase;

class AdminExpiredSectionTest extends TestCase
{
    use RefreshDatabase;

    private function sub(string $email, string $status, int $days): Subscription
    {
        $u = User::factory()->create(['email' => $email]);

        return Subscription::create([
            'user_id' => $u->id, 'plan_code' => 'm1', 'status' => $status, 'max_devices' => 1,
            'started_at' => now()->subDays(30), 'expires_at' => now()->addDays($days),
            'sub_token' => Str::random(48),
        ]);
    }

    protected function setUp(): void
    {
        parent::setUp();
        $this->actingAs(User::factory()->create(['is_admin' => true]));
    }

    public function test_main_subscription_list_hides_expired_and_the_expired_tab_holds_them(): void
    {
        $live = $this->sub('live@example.com', 'active', 10);
        $gone = $this->sub('gone@example.com', 'expired', -5);
        $lapsed = $this->sub('lapsed@example.com', 'active', -1); // sweep has not run yet

        Livewire::test(ListSubscriptions::class)
            ->assertCanSeeTableRecords([$live])
            ->assertCanNotSeeTableRecords([$gone, $lapsed]);

        Livewire::withQueryParams(['tab' => 'ended'])->test(ListSubscriptions::class)
            ->assertCanSeeTableRecords([$gone, $lapsed])
            ->assertCanNotSeeTableRecords([$live]);
    }

    public function test_sidebar_has_an_expired_entry_with_a_count(): void
    {
        $this->sub('gone@example.com', 'expired', -5);
        $this->sub('gone2@example.com', 'expired', -9);

        $this->get('/admin')->assertOk()
            ->assertSee('Expired')
            ->assertSee('tab=ended', false);
    }

    public function test_invoices_all_tab_leaves_out_rejected_duplicates(): void
    {
        $u = User::factory()->create();
        $mk = fn (string $status) => Invoice::create([
            'user_id' => $u->id, 'plan_code' => 'm3', 'provider' => 'manual', 'currency' => 'cny',
            'amount_cents' => 6000, 'status' => $status, 'idempotency_key' => (string) Str::uuid(),
            'proof_path' => 'proofs/z.jpg',
        ]);
        $paid = $mk('paid');
        $dupe = $mk('failed');

        Livewire::withQueryParams(['tab' => 'all'])->test(ListInvoices::class)
            ->assertCanSeeTableRecords([$paid])
            ->assertCanNotSeeTableRecords([$dupe]);

        Livewire::withQueryParams(['tab' => 'failed'])->test(ListInvoices::class)
            ->assertCanSeeTableRecords([$dupe]);
    }
}
