# RAQTIVA Mobile Information Architecture

Status: owner-approved permanent product rule (2026-12-04); implementation and acceptance requirements
Scope: Android/mobile application navigation and future feature placement
Visual authority: `docs/VISUAL_STANDARD_LOCK.md` and the owner's approved home-screen reference image
Product authority: RAQTIVA project mother document (updated 27 Aban 1405)

## Permanent owner rule — founder introduction (approved 2026-12-04)

- The founder introduction, founder identity, portrait, and founder biography must appear **only** in the authenticated Home screen's admin-managed carousel.
- Remove the founder introduction entry and page from Account navigation; Account must not provide a duplicate route to founder information.
- Never expose founder identity or portrait on splash, login, registration, OTP, public APIs, or any pre-login surface.
- The founder carousel slide remains admin-managed and follows the administrator-configured slide order. The default configuration places it first; administrators may change the order.
- This rule supersedes every older product note or implementation that placed founder information under Account > About the League.
- Acceptance: after sign-in, founder content is available through the Home carousel only; no Account menu item, route, or account API response exposes a founder profile.

## Non-negotiable design constraints

- Keep the approved visual identity: deep navy/royal blue stadium atmosphere, luminous gold frames, Persian RTL typography, official logo and five-item bottom navigation.
- Academy and Question Designers Club are separate capabilities. The fixed bottom navigation has five destinations: Home, Exams, Rankings, Academy, and Subscription. Question Designers Club is not a bottom tab; its entry point is Account > Services. Other future capabilities must be placed inside the appropriate destination rather than adding more bottom tabs.
- Preserve existing working flows while adding navigation.
- A planned feature must be visibly marked as unavailable / in preparation until its real API, permissions, data, and acceptance tests exist. Never simulate scores, XP, duels, lessons, payments, support tickets, or AI answers.
- Paid access must never affect the main league score, rank, exam validity, or XP.
- Founder information is displayed only in the first admin-managed home carousel slide after sign-in. Remove the founder introduction from Account navigation entirely; never show founder identity or image before login.
- The home screen remains a concise competition dashboard, not a directory of every product capability.

## Global navigation (fixed)

1. **خانه** — personal competition dashboard and concise shortcuts.
2. **آزمون‌ها** — official night exam first; future practice / diagnostic / adaptive exam types are separate and explicitly excluded from the main league unless the owner changes the rules.
3. **رتبه‌بندی** — national and verified-province league tables; XP/levels are shown in a separate panel and never merged with league points.
4. **آکادمی** — learning experience only: specialist question bank for learners, Trapology Academy, diagnostic learning, AI tutor, study plan, flashcards, and progress analytics.
- **باشگاه طراحان سؤال** — creator workspace for authoring, submitting, tracking, revising, and reviewing proposed tax questions; entered from Account > Services, not the bottom navigation.
5. **اشتراک** — Bazaar plans, purchase, restore, entitlement state, and billing history. Subscription never changes competition fairness.

The account strip on Home opens **حساب کاربری** as a secondary hub, not a bottom-navigation destination.

## Home screen (four primary shortcuts)

- The authenticated Home carousel is administrator-managed; the founder slide is shown only here, after sign-in, in the administrator-configured order.
- Account strip: profile, province verification status, and account settings. It is separate from the four-tile grid.
- The Home grid contains exactly these four tiles:
  1. **آزمون‌های منتشرشده** — published official exams and night-exam entry; in focus mode, the real interactive «میدان رقابت» card remains visible beneath the focus notice.
  2. **تاریخچه نتایج من** — recent finalized results; full history also opens from Account.
  3. **جدول برترین‌ها** — one combined card containing national, verified-province, verified-city, and latest-night-exam standings, with the user's true personal rank shown without replacing the top ten.
  4. **عملکرد من** — personal performance and the official league metrics panel.
- Do not restore separate Home cards for **وضعیت من در لیگ** or **برترین‌های استان**; their relevant information belongs in the performance panel and the combined «جدول برترین‌ها» card.
- Do not add a separate Duel tile to the four-card Home grid. Duels remain unavailable until their complete invitation, connection, answer, and result flow is implemented and tested.
- **اعتراض‌ها و پشتیبانی** remain under Account > پیگیری و پشتیبانی, not in the Home grid.

## Destination detail

### 1. آزمون‌ها
- Official night exam (free and unlimited) is the primary action.
- Published official exams, attempt continuation/recovery, finalized results, and exam rules.
- Future separate shelves: practice, daily/weekly learning tests, diagnostic/adaptive tests. Their results must not enter the main league.
- Exam focus mode may suppress nonessential navigation, but must preserve authentication, exam delivery, secure answer saving, finalization, validation, and anti-cheat operations.

### 2. رتبه‌بندی
- Tabs/segmented views: national league and verified province.
- Explain eligibility and tie-break ordering.
- A separate **XP و سطح کاربر** panel is reserved for the post-core milestone. XP is not league score and cannot be purchased.
- A separate **رتبه‌بندی طراحان سؤال** view is reserved here, with national and province leaderboards, scientific quality score, approved question count, and contribution history. It is independent from the main league ranking and requires verified province for provincial standings.
- Duels, practice, Academy, question-author contributions, and paid activity do not affect the main league.

### 3. آکادمی
This is a standalone learning destination, separate from the Question Designers Club. It is for learners and contains no author submission/review workflow. Use internal learning sections:
- بانک سؤالات تخصصی: subject filters, difficulty (hard / very hard / specialist only for public release), source, legal validity date, explanation, and review status.
- آکادمی تله‌شناسی: trap patterns, distractor analysis, timed solving, and learning paths.
- آزمون تشخیصی و تطبیقی: strengths/weaknesses and next-step plan.
- مربی هوشمند: answers grounded in official sources, validity date, confidence, uncertainty, and expert escalation.
- برنامه یادگیری، فلش‌کارت و تحلیل پیشرفت.
- Heavy Academy/AI workloads are reduced during night-exam focus mode.


### 4. باشگاه طراحان سؤال (Account > Services; not a bottom destination)
This is a separate first-level product area, not a subsection of Academy and not a learning feature:
- Structured question-authoring workspace and four-option submission form: subject, difficulty, correct answer, full explanation, official legal citation, and legal-validity date.
- Drafts, submitted questions, review status, reviewer feedback/rejection reasons, revision and resubmission, appeal of review outcome, and version history.
- Preliminary automated checks for completeness, duplication, difficulty, ambiguity, distractor quality, and source alignment; AI is assistive only.
- Publication into night exams or the public question bank requires expert review and final authorized approval. Unapproved submissions never enter an exam.
- Designer display name/alias is public only with the designer's consent.
- Contribution rewards, if introduced, remain separate from league score and XP; payment cannot buy acceptance or scientific rank.
- Independent designer profile and contribution history; designer national/province tables live inside this destination and remain separate from the main league rankings.

### 5. اشتراک
- Monthly / quarterly / annual Bazaar plans.
- Current entitlement, purchase, restore, pending payment, transaction history, and help.
- Clearly list included Academy/extra-duel entitlements.
- Never sell rank, score, XP, exam priority, or a competitive advantage.

### 6. حساب کاربری (secondary hub)
- Profile and account information.
- Province selection / verification status.
- Exam history and finalized results.
- Appeals and support: existing appeal submissions/status plus future help center, FAQ, and contact/support-ticket channel when implemented.
- No Founder/About-the-Founder page or navigation entry in Account. The founder introduction belongs exclusively to the authenticated home carousel.
- Submitted-question history and designer contribution details are accessible through the Question Designers Club; account may link to that destination.
- Settings, privacy, terms, notification preferences, and sign out.
- No founder data or image on splash, login, registration, OTP, public API, or pre-login pages.

## Future capability placement matrix

| Capability | Permanent destination | Home shortcut |
|---|---|---|
| Night exam | آزمون‌ها | «آزمون‌های منتشرشده» tile; the interactive competition card remains available during focus mode |
| National / province / city league | رتبه‌بندی | One combined «جدول برترین‌ها» tile |
| Duel 1:1 | آزمون‌ها > میدان رقابت / دوئل‌ها | No separate Home tile; unavailable until the complete flow is implemented and tested |
| Specialist question bank | آکادمی > بانک سؤالات | No separate card |
| Trapology Academy | آکادمی > تله‌شناسی | Academy tab |
| AI tutor | آکادمی > مربی هوشمند | Academy tab |
| Diagnostic / adaptive tests | آزمون‌ها and آکادمی learning path | No extra tab |
| XP / levels | رتبه‌بندی > XP (separate from league) | Small separate profile metric when real |
| Flashcards / study planner | آکادمی | No separate card |
| Question Designers Club / submit a question | حساب کاربری > خدمات > باشگاه طراحان سؤال | No separate Home card |
| Designer national / province leaderboard | حساب کاربری > خدمات > باشگاه طراحان سؤال > رتبه‌بندی طراحان | No separate Home card |
| Designer review, approvals, audit trail | Admin panel > مدیریت طراحان و بررسی سؤالات | Admin-only |
| Appeals / support / FAQ | حساب کاربری > پیگیری و پشتیبانی | Not on Home |
| Founder introduction | Home > authenticated admin-managed carousel (first default slide) | Never in Account, login, registration, OTP, or public/pre-login pages |
| Subscription / restore | اشتراک | Existing bottom tab |

## Implementation order and acceptance gates

1. Establish this navigation structure and move appeal/support access to Account without breaking the existing API flow.
2. Build complete destination shells using the approved visual system; future-only sections are clearly unavailable and non-interactive.
3. Connect each feature only when its backend/API and authorization contract are verified.
4. Add automated widget/navigation tests for all destinations, back navigation, login/logout, and focus mode.
5. Run Flutter analyze/tests, build a signed APK, install on physical devices, and verify core flows.
6. Do not merge to `main`, publish, or release without the owner's explicit approval.

## Current known implementation gaps (must not be presented as completed)

- Academy is currently a preparation placeholder.
- Duel is not yet a completed end-to-end feature.
- XP/levels are roadmap items.
- AI tutor and adaptive learning are roadmap items.
- Support center/ticket workflow is not yet implemented.
- Question Designers Club is a separate first-level destination; its submission, review, rewards, and separate designer leaderboards require end-to-end implementation and acceptance tests. Do not show these workflows as live before then.
- Real-device visual validation of the approved home reference remains outstanding.
