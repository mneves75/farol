# Farol on GitHub Pages

Static Brazilian Portuguese and US English pages live at [/farol/](https://mneves75.github.io/farol/) and [/farol/en/](https://mneves75.github.io/farol/en/). Node builds both from one template. UI SDK powers keyboard navigation in the workflow and FAQ. The page uses the system theme until you choose another, then keeps that preference in browser storage.

## Build and check

Use Node 24 or later. From this folder run the following commands.

```sh
npm ci --ignore-scripts
npm run build
npx playwright install chromium
npm test
```

The test serves the output locally under the production subpath. You can use an installed Google Chrome with `BROWSER_CHANNEL=chrome npm test`. For a manual preview run `python3 -m http.server --bind 127.0.0.1 --directory dist 8080`. Open the loopback address on port 8080.

## Publication boundary

Publish only the contents of the generated `dist` directory to the `gh-pages` branch. GitHub Pages serves the root of that branch. The build copies an explicit list of public files. Do not publish the checkout or private job output. Pull request checks have read-only repository permissions and cannot deploy.

The empty `csp-nonce` meta element tells UI SDK to use constructed stylesheets on this static site. The content security policy permits only same-origin scripts and styles. Keep the browser console checks in place when upgrading UI SDK.

The public website has no coordinator access, login, submission API, telemetry, third-party scripts, cookies or hosted models. GitHub handles transport and request logs under its [privacy statement](https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement). The video player loads media from this same site. Use the transcript to read the commands without playing a video.

## Credits

Farol code is MIT licensed. Bundled UI SDK code retains its [Apache-2.0 license](https://github.com/vercel-labs/ui). Geist and Geist Mono are distributed with their SIL Open Font License notices. The tutorial uses synthetic narration generated locally with [Kokoro](https://huggingface.co/hexgrad/Kokoro-82M). The editable, bilingual [script](../tutorial/lessons.json) includes the commands and illustrative output for each chapter.
