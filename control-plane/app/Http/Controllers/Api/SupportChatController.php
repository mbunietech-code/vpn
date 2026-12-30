<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Services\EduHubSupport;
use Illuminate\Http\Client\Response as HubResponse;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * The app's "Help" chat. Nothing is stored here: the signed-in customer's
 * messages go to the MbunieEduHub inbox and the replies are read from it.
 */
class SupportChatController extends Controller
{
    public function show(Request $request, EduHubSupport $hub): JsonResponse
    {
        return $this->relay($hub->call('history', ['customer' => $this->customer($request)]));
    }

    public function store(Request $request, EduHubSupport $hub): JsonResponse
    {
        $data = $request->validate([
            'body' => ['nullable', 'string', 'max:4000', 'required_without:image'],
            'image' => ['nullable', 'image', 'mimes:jpg,jpeg,png,gif,webp', 'max:6144'],
            'reply_to' => ['nullable', 'integer'],
        ]);

        return $this->relay($hub->call('send', array_filter([
            'customer' => $this->customer($request),
            'body' => $data['body'] ?? null,
            'reply_to_id' => isset($data['reply_to']) ? (int) $data['reply_to'] : null,
            'image' => $request->hasFile('image') ? base64_encode((string) $request->file('image')->get()) : null,
        ])));
    }

    public function update(Request $request, EduHubSupport $hub, int $message): JsonResponse
    {
        $data = $request->validate(['body' => ['required', 'string', 'max:4000']]);

        return $this->relay($hub->call('edit', [
            'customer' => $this->customer($request),
            'message_id' => $message,
            'body' => $data['body'],
        ]));
    }

    public function destroy(Request $request, EduHubSupport $hub, int $message): JsonResponse
    {
        return $this->relay($hub->call('delete', ['customer' => $this->customer($request), 'message_id' => $message]));
    }

    public function file(Request $request, EduHubSupport $hub, int $message)
    {
        $res = $hub->call('file', ['customer' => $this->customer($request), 'message_id' => $message]);
        if (! $res || ! $res->successful()) {
            return response()->json(['error' => 'not_available'], $res?->status() === 404 ? 404 : 503);
        }

        return response($res->body(), 200, [
            'Content-Type' => $res->header('Content-Type') ?: 'application/octet-stream',
            'Cache-Control' => 'private, max-age=86400',
        ]);
    }

    /**
     * Who is writing, taken from the signed-in account. Only the platform and
     * app version come from the app, and only as a note for support.
     *
     * @return array<string,mixed>
     */
    private function customer(Request $request): array
    {
        $user = $request->user();
        $clean = fn (string $key) => substr((string) preg_replace('/[^A-Za-z0-9 .+_-]/', '', (string) $request->input($key)), 0, 30);
        $sub = $user->subscriptions()->latest('id')->first();

        $info = implode(' · ', array_filter([
            trim($clean('platform').' '.$clean('version')),
            $sub ? "plan {$sub->plan_code} ({$sub->status}".($sub->expires_at ? ', until '.$sub->expires_at->format('Y-m-d') : '').')' : 'no plan',
        ]));

        return array_filter([
            'id' => $user->id,
            'name' => $user->name,
            'contact' => $user->email ?: $user->phone,
            'eduhub_user_id' => $user->eduhub_user_id,
            'info' => $info,
        ]);
    }

    private function relay(?HubResponse $res): JsonResponse
    {
        if ($res && $res->successful()) {
            return response()->json($res->json(), $res->status());
        }

        if ($res?->status() === 422) {
            return response()->json(['message' => $res->json('message')], 422);
        }

        return response()->json([
            'error' => 'support_unavailable',
            'message' => 'Support chat is not reachable right now. Email support@mbuniehub.com.',
        ], 503);
    }
}
