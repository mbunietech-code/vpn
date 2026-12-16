<?php

namespace Tests\Feature;

use App\Filament\Resources\Nodes\Pages\ListNodes;
use App\Models\Node;
use App\Models\User;
use Filament\Facades\Filament;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Livewire\Livewire;
use Tests\TestCase;

class NodeRebootButtonTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->actingAs(User::factory()->create(['is_admin' => true]));
    }

    public function test_reboot_button_stamps_the_request_for_the_node_to_pick_up(): void
    {
        $node = Node::create([
            'name' => 'Kuala Lumpur 1', 'region' => 'my', 'public_host' => 'n1.mbuniehub.com',
            'api_secret' => 'node-token-0123456789abcdef', 'status' => 'online',
        ]);

        Livewire::test(ListNodes::class)->callTableAction('reboot', $node);

        $this->assertNotNull($node->fresh()->reboot_requested_at);
    }
}
