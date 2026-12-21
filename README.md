# CareerTwin

[Open the CareerTwin pilot](https://careertwinai.web.app/). The web interface is hosted on Firebase. The API and reminders depend on the pilot laptop and its temporary tunnel being online.

Run `.\demo.cmd` in Windows PowerShell and open [CareerTwin](http://localhost:8000/). Use **Continue with Google**, **Sign up** or **Sign in**. Everyone has one personal workspace. Use **Classes** in the top bar to join a group or manage one.

## A classroom walkthrough

1. Sign in using three different accounts in separate browser profiles. Email and password accounts receive a verification link. Open it, then select **Classes → I’ve verified my email**. For a new link select **Send verification email**.
2. In the first account, choose **Classes → Create class**. The creator becomes **Mentor1**. Copy the code and share it privately with intended students.
3. In the second account, choose **Classes → Join class**. Enter the code, check the class and mentors and choose **Join and share**. Classmates cannot open one another’s records.
4. Let the third person sign in and verify their email. In the first account use **Add Mentor2** and enter the third person’s verified email. Do not have this person join as a student in that class. Each class supports one Mentor2. Mentor1 can replace Mentor2 by removing them first.
5. Both mentors can open **Students** for one class or **All students** for the combined list. Search by name, role, class or skill. **Compare with a job** checks the supplied skills and cutoffs. Open a record to inspect the evidence, send a private message or download a CSV. Stars last until the list is closed. Students read messages in **Profile → Messages**.
6. From one class, **Students → Compare with a job → Post job to class** publishes a reviewed listing with an HTTPS source to the opportunity planner. Use **Opportunities** to suggest, approve or post events in that class.
7. Students and Mentor2 can leave a class. Mentor1 can remove members. Access through other shared classes can continue. Previously downloaded records stay with their recipients. Certificate originals and personal application plans stay private.

See the [pilot guide](CAMPUS_PILOT.md) for setup, tests and evaluation.

## Student workflow

1. Open **Profile → Import résumé**. Check personal links, contact details, education, skills and history. Tap a record to edit dates, semester or skills. Uncheck unwanted records. Use **Continue to profile → Save profile and history** to save the reviewed data. You can preview the [fictional sample](examples/resume-sample.txt) and go back without saving.
2. On **Home → Career goal**, choose **Compare careers** or **Switch role**. Search by role or skill. The percentage is the fraction of the role’s required skills you have listed. Switching careers keeps your history. Expand a skill to see linked work and compare the last seven days of practice with the previous seven. Use **Log practice**, **Learn** or **Rate skill**. The separate portfolio score uses academics, self-ratings and recorded activities. Neither measure predicts hiring.
3. In **Learn**, students can suggest a local workshop, internship or hackathon. For an event announced in a class or club, select **In person** and enter its venue and city. The link is optional. Select the relevant class. Mentors can review submissions in **Learn → Student suggestions** or publish directly. Only that class sees these listings. The team must collect these notices from organisers. The app has no automatic access to private groups.
4. Select **Remind me** on a course or listing. Home lists scheduled reminders. Enable **Study reminders** from the bell to receive browser alerts, or import **Save calendar alert** into your calendar. Removing a reminder in CareerTwin leaves imported calendar events untouched.
5. **Profile → My certificates → Add certificate** accepts PNG, JPEG and PDF uploads up to 25 MB and 12 pages. The scanner checks supported Coursera, Credly and NPTEL QR links. An issuer lookup sends the credential URL to that issuer. The API checks returned HTML for the profile name and activity title. Redirects, sign-in pages, dynamic pages and unsupported links need manual review. Only an issuer can confirm authenticity. Students can view, download or delete their own originals.
6. **Profile → Resume builder → Update résumé** refreshes recorded skills and history. **Tailor to a job** uses a supplied role, company and reviewed posting requirements. Review the editable draft and export the PDF before leaving. The app does not overwrite an uploaded résumé.

## Browser notifications and live opportunities

1. Sign in. Open the bell at the top of CareerTwin or select **Learn → Live opportunities**. The listings work without granting notification permission. Select a filter or search for a title, place or organiser. Follow **View listing** to check the original offer.
2. Select **Public websites**, **My classes** and/or **Study reminders**. Class alerts require a verified email and a student membership. Select **Enable browser alerts**, allow notifications in the browser prompt and try **Send test**. Use **Turn off** to unsubscribe this browser. Signing out also requests unsubscription. Check the OS notification settings if a successful test is silent.
3. To test a scheduled alert, choose **Remind me** and select a time a few minutes ahead. To test a class post, have a mentor publish an opportunity after you subscribe. The student can close the tab while the API and browser push service stay online. Clicking a notification opens CareerTwin. Sign in again if prompted.

The API checks [Greenhouse public job boards](https://docs.greenhouse.io/job-board.html) for Enterpret, CloudSEK and Groww internships or trainee roles in India, [The Carpentries](https://feeds.carpentries.org/full_list.html) for upcoming Indian workshops and [GTM Hackathons](https://gtmhackathons.com/hackathon-api) for online, hybrid or India-based competitions. These sources cover a subset of opportunities. A listing may have additional eligibility rules or close early. Confirm details with the organiser. Private class listings still require a mentor to post or approve them.

The initial sync creates a quiet baseline. Public feeds refresh hourly, with retries after 15 minutes on failure. Offline sources and expired dates are hidden. The worker checks opted-in classes and reminders every 30 seconds. Study reminders have a 20-minute catch-up window. New opportunity notifications have a 24-hour window. Updates may be grouped and delivery depends on the browser, operating system and connectivity.

Run one API worker for notifications, with persistent private storage at `private/alerts` or `CAREERTWIN_ALERT_DIR`. Keep `vapid.pem` secret and stable between releases. Configure `WEB_PUSH_CONTACT` as a monitored mailto URI for deployment. Only the local launcher can use localhost directly. Serve the deployed website over HTTPS. Browser push subscriptions are private, device-scoped records in the server-only Firestore collection `webPushDevices`. Notification payloads contain a topic and a count. No résumés or student data are sent to public feeds. To pause the background worker set `CAREERTWIN_ALERTS=0` and restart the API. For automated checks run `flutter test --no-pub`, `node --test test/browser_alerts.test.cjs` and the backend tests with the Firestore emulator.

## Email notifications

Open **Notifications → Email alerts**. Choose mentor messages, class opportunities, public opportunities or reminders, then save. Email is opt-in and independent of browser push. The recipient is the verified Firebase sign-in address. Mentors send an in-app message from the student record. The shared CareerTwin mailbox sends the mentor’s name and a link to the app. The student opens **Profile → Messages** for the private text.

Mentor posts and approved submissions in **Learn** and jobs published from the class roster trigger **My classes** email alerts for subscribed students. **Mentor messages** alerts only the intended recipient. The API must stay running.

Choose **Home → Today’s checklist → Task email reminders** and select **Unfinished tasks**. Pick a time and save before the scheduled minute. The default is 7 PM at the device’s local UTC offset. Re-save after a time zone or daylight saving change. Each day the worker checks tasks saved from **Task** or **Add to today** once, with a 30-minute catch-up window. Completed items, removed tasks and unsaved suggestions are skipped. Tasks added after that day’s check do not trigger a second email.

For local use, fill in the ignored file `private/mail.env`. Use `MAIL_FROM`, `SMTP_HOST`, `SMTP_PORT` (465 for implicit TLS or 587 for STARTTLS), `SMTP_USER` and `SMTP_PASSWORD`. Use a provider-issued SMTP credential. For deployment, provide those settings as server secrets and set `CAREERTWIN_PUBLIC_URL` to the public HTTPS origin. Do not put credentials in Flutter or source control. The worker checks settings every 30 seconds. Refresh the bell and select **Send test email** from a subscribed account to confirm delivery.

## How résumé import works

The API accepts PDF (up to 12 pages), DOCX, UTF-8 TXT, PNG and JPEG files up to 6 MB. Photos and PDF pages with little selectable text use local OCR. Install Tesseract with the appropriate language data on the server or enable Windows OCR. Word documents need readable text. Multi-column layouts, embedded images, unclear scans and unusual headings may need corrections. Use **Check extracted text** to compare the scan with the suggestions.

The original file and raw extraction are discarded after review. The résumé email is independent of your sign-in email. The server saves the reviewed profile in `users/{uid}` and `students/{uid}`, private sections in `students/{uid}/resume/private`, and history in `students/{uid}/activities`. Class mentors can see shared career details including professional links, skills and activity descriptions. Keep private information out of those fields.

Re-importing matches records by type, title and organisation. Check repeated placements with identical titles and organisations and distinguish them by adding a term to their title. Deselecting an existing imported entry removes it when saved. Manually recorded activities remain intact. The app keeps month-only dates as written. It does not assign proficiency levels from text. Imported certificates are self-reported until separately checked.

## Private files and deployment

The API keeps certificate originals in `private/certificates/originals.sqlite3` with a 100 MB limit per account. Set `CAREERTWIN_VAULT_DIR` to a persistent directory outside the static web root on a single backend host. Protect the disk and backups and define retention before collecting real documents. Files on ephemeral hosting can disappear on restart. The file store and Firestore are separate. If a history save fails after a file upload, check **My certificates** before retrying.

Serve the web build and API over HTTPS on the same host, configure Firebase Auth for that host and provide the Firebase Admin credential on the server only. The launcher binds to loopback for local use. A separate Flutter host needs the correct `API_BASE_URL` ending in `/api` and the backend's `FRONTEND_URL` set to the web origin.

## Checking the student workflow

Run `flutter test --no-pub` from the project root. Run `.venv\Scripts\python.exe -m unittest discover -s tests -v` from `backend` for document processing, access checks and file isolation.

To test Firestore rules, start the local Firestore emulator on `127.0.0.1:8791`. Run `npm ci --prefix scripts/firestore-tests` and then `node scripts/firestore-tests/validate.mjs` from the project root. To include classroom integration tests, set `$env:FIRESTORE_EMULATOR_HOST="127.0.0.1:8791"` in a separate test terminal before running the Python suite. Both suites use isolated demo namespaces. Denied operations are expected for anonymous users and cross-account requests.

## Architecture

* Flutter runs the posting comparison and workshop estimates on the device. Students review extracted terms and cutoffs. A private application tracker stores confirmed fields in Firestore.
* Firebase Authentication manages sign-in and passwords. Firestore holds personal records, messages and classrooms. FastAPI checks class membership and grants access per class. Neither role claims nor editable profile fields grant administrative access.
* FastAPI serves the compiled web client and API from one local origin. NetworkX provides prerequisite paths. SQLite caches public role notes and embeddings. LangGraph orchestrates retrieval and optional generation.
* The synthetic classifier and the readiness rubric are separate from the planner's criteria checks.

## Quick Start Guide

### Run the whole app with one command (Windows PowerShell)

From the project root, start the browser build and API together.

~~~powershell
.\demo.cmd
~~~

Open http://localhost:8000/ once Uvicorn reports application startup. The launcher reuses installed dependencies and the last web build when current. The first run or a source change can take longer. Use the -Refresh option to reinstall requirements and recompile. Press Ctrl+C in the original terminal to stop. For Flutter development on an emulator, use the following command.

~~~powershell
powershell -ExecutionPolicy Bypass -File .\run_app.ps1 -Device emulator-5554
~~~

### 1. Prerequisites
- Python 3.10+
- Flutter SDK with Dart 3 (web build prepared with Flutter 3.24.3)
- Android Studio and an emulator only for Android development

---

### 2. Backend Setup & Run

1. Navigate to the `backend/` directory:
   ```bash
   cd backend
   ```

2. Install Python dependencies:
   ```bash
   python -m pip install -r requirements.txt
   ```

3. Configure environment variables (copy `.env.example` to `.env`):
   ```bash
   MODEL_PATH=models/career_model.pkl
   FIREBASE_PROJECT_ID=
   FIREBASE_SERVICE_ACCOUNT_PATH=serviceAccountKey.json
   PORT=8000
   ```

4. Start the FastAPI backend server:
   ```bash
   python -m uvicorn main:app --host 127.0.0.1 --port 8000 --reload
   ```

5. Access interactive Swagger API documentation:
   - **Swagger UI**: http://localhost:8000/docs
   - **Health Check**: http://localhost:8000/api/health

---

### 3. Optional demonstration classifier

Run the following in the project root to regenerate a local synthetic bundle and then restart the server.

~~~powershell
.\backend\.venv\Scripts\python.exe -B backend\scripts\train_model.py --local
~~~

This uses 1,000 generated rows. It stores the model, scaler and encoder under the scikit-learn version in backend/.cache/. The local demo bundle takes precedence over an older default bundle. An explicit custom MODEL_PATH takes precedence over the demo. Use only trusted artifacts. Missing or incompatible bundles fall back to skill weights. See /api/system/status for the active mode.

### 4. Campus records

[Campus pilot guide](CAMPUS_PILOT.md) covers Firebase configuration, class access and testing. Use a separate project and review the rules before using real student information. Never seed synthetic profiles into the campus database.

### 5. Frontend Setup & Run (Flutter)

1. Launch Android Emulator (Pixel 7):
   ```bash
   flutter emulators --launch Pixel_7
   ```

2. Start the Flutter application:
   ```bash
   flutter run -d emulator-5554
   ```

The Flutter app automatically connects to the FastAPI backend at `http://10.0.2.2:8000/api`.

---

## API Endpoints Summary

- `GET /api/health` — Health check & ML status
- `GET /api/alerts` — Public listings, joined class opportunities and the signed-in user's study reminders
- `PUT /api/alerts/device` and `DELETE /api/alerts/device` — Enable, update or remove a browser subscription
- `POST /api/alerts/status` and `POST /api/alerts/test` — Check browser settings or request a private test alert
- `POST /api/portfolio/resume` — Parse a file for the signed-in owner without writing profile data
- `GET /api/portfolio/resume/profile` — Read the owner's private sections, imported entries and revision
- `PUT /api/portfolio/resume/profile` — Save a reviewed profile, sections and history in one transaction
- `POST /api/campus/account` — Create or refresh a personal workspace using a Firebase ID token
- `GET /api/classes` and `POST /api/classes` — List memberships or create a class
- `POST /api/classes/join` — Preview the class, then confirm student membership
- `POST /api/classes/{code}/mentor2` and `DELETE /api/classes/{code}/mentor2` — Manage the second mentor
- `GET /api/classes/people` — Deduplicated records across managed classes, optionally filtered by code
- `GET /api/classes/{code}/members/{id}` — Check access again and return a career record
- `DELETE /api/classes/{code}/members/{id}` — Leave or remove a member
- `POST /api/classes/{code}/messages/{id}` — Send a message to a class member
- `GET /api/students/{id}/digital-twin` — Complete Digital Twin profile
- `GET /api/students/{id}/readiness` — Career Readiness Score & breakdown
- `POST /api/students/{id}/activities` — Add activity & recalculate score
- `POST /api/predict-career` — Career role predictions (ML or Rule-based)
- `GET /api/students/{id}/recommendations` — Source-verified catalogue items if available, plus next action


Application endpoints require a Firebase bearer token. Health and system diagnostics are public. See [local API documentation](http://localhost:8000/docs) for request schemas. The web client uses Firestore directly for the application tracker, drive feed and activity history.
