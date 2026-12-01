# Hosting Convertly's Privacy Policy

Google Play and Apple App Store both require a publicly reachable `https://` Privacy Policy URL. A self-contained static page is ready at `docs/privacy-policy/index.html`.

---

## Option A: GitHub Pages (Recommended, Free)
1. Push your `main` branch (after merging `final-release`) to GitHub.
2. Open your repository on GitHub -> **Settings** -> **Pages**.
3. Under **Build and deployment**:
   - **Source:** `Deploy from a branch`
   - **Branch:** `main` (or your default branch) and folder **`/docs`**.
   - Click **Save**.
4. Wait 1–2 minutes for GitHub Pages to publish. Your Privacy Policy URL will be:
   `https://<your-github-username>.github.io/<your-repo-name>/privacy-policy/`
5. Open that URL in a browser (including incognito) and verify it loads with HTTPS and no errors.

## Option B: Google Sites (Alternative, Free)
1. Go to [sites.google.com](https://sites.google.com) and create a new blank site titled `Convertly Privacy Policy`.
2. Copy the plain text from `docs/convertly-legal-content.md` (Page 2: Privacy Policy) into the page.
3. Click **Publish**, choose a web address, and set **Who can view my site** to **Anyone**.
4. Copy the published `https://sites.google.com/view/...` URL.

---

## Where to Enter the URL

### Google Play Console
1. Open your app -> **Policy and programs** -> **App content** -> **Privacy policy** -> **Start / Manage**.
2. Paste your public `https://...` Privacy Policy URL and click **Save**.

### Apple App Store Connect
1. Open your app -> **General** -> **App Information** -> **Privacy Policy URL**.
2. Paste your public `https://...` Privacy Policy URL and click **Save**.
