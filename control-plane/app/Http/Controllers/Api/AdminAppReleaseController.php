<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use Illuminate\Http\JsonResponse;
use Illuminate\Support\Facades\Storage;
use Symfony\Component\HttpFoundation\BinaryFileResponse;

/**
 * Updates of the Mbunie Admin app, for signed-in admins only. To publish:
 * put the APK and latest.json {version, build, file, sha256} in
 * storage/app/private/admin-app/ (the local disk's admin-app/ folder).
 */
class AdminAppReleaseController extends Controller
{
    public function latest(): JsonResponse
    {
        $release = $this->release();

        return response()->json($release
            ? ['version' => $release['version'], 'build' => $release['build'], 'sha256' => $release['sha256']]
            : ['build' => 0]);
    }

    public function download(): BinaryFileResponse
    {
        $release = $this->release();
        abort_unless($release, 404);

        return response()->download(Storage::disk('local')->path('admin-app/'.$release['file']), 'mbunie-admin.apk', [
            'Content-Type' => 'application/vnd.android.package-archive',
        ]);
    }

    /** @return array{version: string, build: int, file: string, sha256: string}|null */
    private function release(): ?array
    {
        $disk = Storage::disk('local');
        $r = json_decode((string) $disk->get('admin-app/latest.json'), true);
        if (! is_array($r) || ! isset($r['version'], $r['build'], $r['file'], $r['sha256'])) {
            return null;
        }
        $r['file'] = basename((string) $r['file']);
        $r['build'] = (int) $r['build'];

        return $disk->exists('admin-app/'.$r['file']) ? $r : null;
    }
}
