# Server-only feature integration audit — 2026-12-02

## Baseline
- Unified candidate: `integration/raqtiva-release-unified-final-20261202`
- Baseline commit: `6d8d891ee83a7e6a578f138807fe5f4c02750621`
- Server checkout HEAD reported by the read-only package: `cd869feaa53041be7e44da3ea058e6fa0b165206`

## Applied in this integration branch
- Removed the duplicate `accounts.0002_user_province_verification` migration. It repeated the province columns already added by the production-aligned `0002_user_province_user_province_verified_and_more` migration.
- Added `accounts.0003_user_city_verification`, dependent on the production-aligned province migration, to add only city and city-verification fields. This resolves the duplicate 0002 migration leaf and avoids re-adding province columns.

## Already represented in the unified candidate; do not copy the parallel snapshot wholesale
- Academy app and its editorial/content migrations.
- Support app.
- Exam focus mode and middleware.
- Staff-role synchronization and admin dashboard modules.
- League appeals and scoring services.
- CafeBazaar subscription flow, payment models, and current integration tests.
- Admin-managed showcase carousel in `notifications`.

The server's `premium-release` directory is a parallel backend snapshot containing substantial overlap with these modules. It is not safe to replace the unified candidate with it.

## Server-only items requiring selective integration
1. Regulation archive/sync utilities: `listing`, `extractor`, `pdf_archive`, `archive_store`, `regulations_scan`, and `regulations_sync`. The unified candidate already has regulation models and the initial migration; these utilities need dependency and security review before being wired in.
2. Question batch validation/import tools. The server importer uses legacy difficulty value `specialized`; the unified model uses `specialist`. The importer must normalize this value and keep imports in DRAFT state.
3. Five JSON question batches. These are source material only and must not be auto-published. All legal sources still require human verification.
4. Province/city JSON data and lookup helper. The large city dataset needs size/licensing review and a client/API integration decision before addition.
5. Legacy Bazaar helper modules. The unified candidate already has `payments/bazaar.py`; the server's `bazaar_client.py` and `bazaar_services.py` must not be copied as a second payment implementation without a behavior/security comparison.
6. Phone-number throttle helper. It imports a serializer helper not present under that name in the unified candidate and therefore requires adaptation before use.
7. Separate `showcase` app. Do not install beside `notifications.ShowcaseSlide`; that would create a duplicate content system. The latest owner requirement keeps founder information in Account → About League → Founder Introduction, not in the home carousel.

## Explicitly excluded
- `issue_local_otp.py`: local/dev-only OTP helper; must not be exposed in production.
- `*.before_*`, `*.backup-*`, and premium backup snapshots: retained as historical evidence, not application modules.
- Accidental shell-command filenames and staticfiles build output.
- `Caddyfile.enamad-test` and internal compose configuration: environment-specific deployment artifacts, not portable application features.

## Verification status
- No production server or database was changed.
- No migrations were executed.
- No backend tests, Flutter tests/analyze, web build, APK/AAB build, or deployment were run as part of this audit.
- This branch is a non-production integration branch and must be reviewed before merging.
