<?php

namespace Tests\Feature;

use App\Http\Middleware\VerifyPartnerSignature;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\Client\Request as HubRequest;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Http;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class SupportChatTest extends TestCase
{
    use RefreshDatabase;

    private const SECRET = 'test-secret-test-secret-test-secret-123';

    protected function setUp(): void
    {
        parent::setUp();
        config(['services.eduhub.partner_secret' => self::SECRET, 'services.eduhub.url' => 'https://hub.test']);
    }

    public function test_a_guest_cannot_use_the_chat(): void
    {
        $this->getJson('/api/support/chat')->assertUnauthorized();
    }

    public function test_a_message_goes_to_the_hub_signed_and_in_the_callers_own_name(): void
    {
        Http::fake(['hub.test/*' => Http::response(['data' => ['id' => 1]], 201)]);
        $user = User::factory()->create(['email' => 'mtu@example.com']);
        Sanctum::actingAs($user);

        // A customer id sent by the app is ignored.
        $this->postJson('/api/support/chat', ['body' => 'Haiunganishi', 'platform' => 'android', 'version' => '1.0.30', 'customer' => ['id' => 999]])
            ->assertCreated()->assertJsonPath('data.id', 1);

        Http::assertSent(function (HubRequest $request) use ($user) {
            $ts = (int) $request->header('X-Mvpn-Timestamp')[0];

            return $request->url() === 'https://hub.test/api/partner/vpn/chat/send'
                && $request['customer']['id'] === $user->id
                && $request['customer']['contact'] === 'mtu@example.com'
                && str_starts_with($request['customer']['info'], 'android 1.0.30')
                && $request->header('X-Mvpn-Signature')[0] === VerifyPartnerSignature::sign(self::SECRET, $ts, 'POST', '/api/partner/vpn/chat/send', $request->body());
        });
    }

    public function test_a_photo_is_passed_on_and_a_hub_outage_is_said_plainly(): void
    {
        Http::fake(['hub.test/*' => Http::sequence()->push(['data' => ['id' => 2]], 201)->push('down', 502)]);
        Sanctum::actingAs(User::factory()->create());

        $this->post('/api/support/chat', ['image' => UploadedFile::fake()->image('shot.png')], ['Accept' => 'application/json'])->assertCreated();
        Http::assertSent(fn (HubRequest $r) => base64_decode((string) ($r['image'] ?? ''), true) !== false && ($r['image'] ?? '') !== '');

        $this->getJson('/api/support/chat')->assertStatus(503)->assertJsonPath('error', 'support_unavailable');
    }
}
