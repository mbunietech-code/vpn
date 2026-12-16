# Mbunie Admin

Phone app for VPN admins: customers (block / allow, add days, grant a plan),
devices (remove / allow) and payments (proof, approve, reject).

It talks to `/api/admin/*` on the control plane with the admin panel's email
and password. Build: `flutter build apk --release --target-platform android-arm64`.
Logo: `python tool/make_logo.py`.
