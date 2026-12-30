<?php

use App\Http\Controllers\Api\AdminAppController;
use App\Http\Controllers\Api\AdminAppReleaseController;
use App\Http\Controllers\Api\AuthController;
use App\Http\Controllers\Api\CheckoutController;
use App\Http\Controllers\Api\DevController;
use App\Http\Controllers\Api\NodeController;
use App\Http\Controllers\Api\PartnerAdminController;
use App\Http\Controllers\Api\PartnerController;
use App\Http\Controllers\Api\PaymentController;
use App\Http\Controllers\Api\PlanController;
use App\Http\Controllers\Api\SubscriptionController;
use App\Http\Controllers\Api\SupportChatController;
use App\Http\Controllers\DownloadController;
use App\Http\Middleware\EnsureAdminApp;
use App\Http\Middleware\RejectRevokedDevice;
use App\Http\Middleware\VerifyPartnerSignature;
use Illuminate\Support\Facades\App;
use Illuminate\Support\Facades\Route;

/*
|--------------------------------------------------------------------------
| App-facing API  (base: /api)
|--------------------------------------------------------------------------
*/

Route::prefix('auth')->middleware(RejectRevokedDevice::class)->group(function () {
    Route::post('otp/request', [AuthController::class, 'requestOtp'])->middleware('throttle:10,1');
    Route::post('otp/verify', [AuthController::class, 'verifyOtp'])->middleware('throttle:10,1');
    // VIP event pass code (from the QR pass page): signs in with no account.
    Route::post('vip', [AuthController::class, 'vip'])->middleware('throttle:10,1,vip-claim');
});

Route::get('plans', [PlanController::class, 'index']);
Route::get('payment-methods', [PaymentController::class, 'methods']);
Route::get('app/version', [DownloadController::class, 'appVersion']);

Route::middleware(['auth:sanctum', RejectRevokedDevice::class])->group(function () {
    Route::get('me', [AuthController::class, 'me']);
    Route::post('auth/logout', [AuthController::class, 'logout']);

    // Automatic providers (Stripe / Cryptomus) — kept for v2
    Route::post('checkout', [CheckoutController::class, 'store'])->middleware('throttle:20,60');

    // v1 manual flow
    Route::post('checkout/manual', [PaymentController::class, 'createManualInvoice'])
        ->middleware('throttle:20,60');
    Route::post('invoices/{invoice}/proof', [PaymentController::class, 'uploadProof'])
        ->middleware('throttle:10,60');

    Route::get('subscription', [SubscriptionController::class, 'show']);
    Route::post('subscription/device', [SubscriptionController::class, 'registerDevice']);

    // "Help" chat, answered from the MbunieEduHub inbox.
    Route::get('support/chat', [SupportChatController::class, 'show'])->middleware('throttle:60,1,support-read');
    Route::post('support/chat', [SupportChatController::class, 'store'])->middleware('throttle:15,1,support-send');
    Route::put('support/chat/messages/{message}', [SupportChatController::class, 'update'])
        ->whereNumber('message')->middleware('throttle:20,1,support-change');
    Route::delete('support/chat/messages/{message}', [SupportChatController::class, 'destroy'])
        ->whereNumber('message')->middleware('throttle:20,1,support-change');
    Route::get('support/chat/messages/{message}/file', [SupportChatController::class, 'file'])
        ->whereNumber('message')->middleware('throttle:60,1,support-file');

    if (App::environment('local')) {
        Route::post('dev/pay', [DevController::class, 'pay']);
    }
});

/*
|--------------------------------------------------------------------------
| Node-agent API  (bearer = per-node secret)
|--------------------------------------------------------------------------
*/
Route::prefix('node')->group(function () {
    Route::get('peers', [NodeController::class, 'peers']);
    Route::post('health', [NodeController::class, 'health']);
    Route::get('command', [NodeController::class, 'command']);
    Route::post('openvpn-profile', [NodeController::class, 'openvpnProfile']);
    // Per-customer traffic, once a minute (agent >= 0.5.0). Each throttle has
    // its own prefix: a plain one is keyed by IP alone, so it would share its
    // counter with every other throttled call from the node's IP (the hourly
    // security post, apps going through the KL1 relay).
    Route::post('usage', [NodeController::class, 'usage'])->middleware('throttle:20,1,node-usage');
    // Daily security check of the server (node/security/mbunie-security-check.sh).
    Route::post('security', [NodeController::class, 'security'])->middleware('throttle:30,60,node-security');
});

/*
|--------------------------------------------------------------------------
| Partner API for MbunieEduHub  (HMAC-signed, see VerifyPartnerSignature)
|--------------------------------------------------------------------------
*/
Route::prefix('partner')
    ->middleware([VerifyPartnerSignature::class, 'throttle:120,1'])
    ->group(function () {
        Route::get('stats', [PartnerController::class, 'stats']);
        Route::get('customers/{eduhubUserId}', [PartnerController::class, 'customer'])->whereNumber('eduhubUserId');
        Route::post('activations', [PartnerController::class, 'activate']);

        // VPN management from the EduHub admin (see PartnerAdminController).
        Route::prefix('admin')->controller(PartnerAdminController::class)->group(function () {
            Route::get('customers', 'customers');
            Route::get('customers/{user}', 'customer')->whereNumber('user');
            Route::post('customers/{user}/status', 'setCustomerStatus')->whereNumber('user');
            Route::post('customers/{user}/grant', 'grant')->whereNumber('user');
            Route::post('subscriptions/{subscription}/extend', 'extend')->whereNumber('subscription');
            Route::post('subscriptions/{subscription}/suspend', 'suspend')->whereNumber('subscription');
            Route::post('subscriptions/{subscription}/restore', 'restore')->whereNumber('subscription');
            Route::get('devices', 'devices');
            Route::post('devices/{device}/remove', 'removeDevice')->whereNumber('device');
            Route::post('devices/{device}/allow', 'allowDevice')->whereNumber('device');
            Route::get('invoices', 'invoices');
            Route::get('invoices/{invoice}/proof', 'proof')->whereNumber('invoice');
            Route::post('invoices/{invoice}/approve', 'approve')->whereNumber('invoice');
            Route::post('invoices/{invoice}/reject', 'reject')->whereNumber('invoice');
            Route::get('plans', 'plans');
            Route::put('plans/{plan}', 'updatePlan')->whereNumber('plan');
        });
    });

/*
|--------------------------------------------------------------------------
| Mbunie Admin phone app  (admin email + password, token ability "admin")
|--------------------------------------------------------------------------
*/
Route::prefix('admin')->group(function () {
    Route::post('login', [AdminAppController::class, 'login'])->middleware('throttle:5,1,admin-app-login');

    Route::middleware(['auth:sanctum', EnsureAdminApp::class, 'throttle:240,1,admin-app'])->group(function () {
        Route::get('stats', [PartnerController::class, 'stats']);
        Route::get('app', [AdminAppReleaseController::class, 'latest']);
        Route::get('app/apk', [AdminAppReleaseController::class, 'download']);
        Route::controller(AdminAppController::class)->group(function () {
            Route::post('logout', 'logout');
            Route::get('customers', 'customers');
            Route::get('customers/{user}', 'customer')->whereNumber('user');
            Route::post('customers/{user}/status', 'setCustomerStatus')->whereNumber('user');
            Route::post('customers/{user}/grant', 'grant')->whereNumber('user');
            Route::post('subscriptions/{subscription}/extend', 'extend')->whereNumber('subscription');
            Route::post('subscriptions/{subscription}/suspend', 'suspend')->whereNumber('subscription');
            Route::post('subscriptions/{subscription}/restore', 'restore')->whereNumber('subscription');
            Route::get('devices', 'devices');
            Route::post('devices/{device}/remove', 'removeDevice')->whereNumber('device');
            Route::post('devices/{device}/allow', 'allowDevice')->whereNumber('device');
            Route::get('invoices', 'invoices');
            Route::get('invoices/{invoice}/proof', 'proof')->whereNumber('invoice');
            Route::post('invoices/{invoice}/approve', 'approve')->whereNumber('invoice');
            Route::post('invoices/{invoice}/reject', 'reject')->whereNumber('invoice');
            Route::get('plans', 'plans');
        });
    });
});
