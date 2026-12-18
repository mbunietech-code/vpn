<x-mail::message>
# Order #{{ $invoice->id }} imeidhinishwa yenyewe

**{{ $customer }}** ametuma screenshot ya malipo, na VPN yake **imewashwa tayari**.

<x-mail::panel>
**{{ $amount }}** · plan {{ strtoupper($invoice->plan_code) }} · {{ ucfirst($invoice->payment_method ?? $invoice->provider) }}
@if (! empty($invoice->meta['user_note']))
<br>Ujumbe: “{{ $invoice->meta['user_note'] }}”
@endif
</x-mail::panel>

Kagua screenshot ukipata nafasi. Kama ni ya uongo, fungua order #{{ $invoice->id }} kwenye Payments, bonyeza **Reject** — huduma aliyopata inakatwa.

<x-mail::button :url="$reviewUrl">Fungua Payments</x-mail::button>

Mbunie VPN
</x-mail::message>
