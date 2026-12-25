# dab

AppDabCLI provides `dab` (the command-line interface) and `dab-mcp` (the MCP server) for App Store Connect automation, built on AppDabKit. Both are distributed together.

Contributors adding a CLI command for an AppDabKit action should follow [Adding a Typed CLI Command](Documentation/AddingCLICommand.md). Each CLI command uses named options and a typed action input.

## Install with Homebrew

On macOS 15 or later, add the AppDab tap and install the CLI:

```sh
brew tap appdab/tap
brew install --cask appdab-cli
dab --help
```

## Install with mise

On macOS 15 or later, use this command once the first stable release with the new ZIP layout is published:

```sh
mise use -g github:AppDab/AppDabCLI
mise exec -- dab --help
```

To install a prerelease, append its version without the leading `v` to the tool name, for example `@0.0.4`. Releases through `0.0.4` also need `strip_components=0` to preserve the signed app bundle for AppDab's shared Keychain:

```sh
mise use -g 'github:AppDab/AppDabCLI[strip_components=0]@0.0.4'
```

Omit `-g` to pin the CLI in a project's `mise.toml`.

## MCP server

The same installation also provides the MCP server over standard input/output:

```sh
dab-mcp
```

Configure your MCP client to **launch** the command (do not run a separate server first). GUI clients may not inherit your shell's `PATH`; use the absolute path printed by `command -v dab-mcp` after installing with Homebrew. For mise or manual installation, use the absolute path to `AppDabCLI.app/Contents/Helpers/AppDabMCP.app/Contents/MacOS/dab-mcp` inside the installation directory. Keep the signed app bundle intact.

For clients with JSON configuration, use:

```json
{
  "mcpServers": {
    "appdab": {
      "command": "/absolute/path/to/dab-mcp"
    }
  }
}
```

For Codex, the corresponding TOML configuration is:

```toml
[mcp_servers.appdab]
command = "/absolute/path/to/dab-mcp"
```

After restarting the client, discover the tools and call `list_accounts`. The signed CLI and MCP share AppDab's API keys and use the same audit database. Local paths are resolved by the server on this Mac; pass absolute paths for uploads and downloads. macOS privacy permissions may still be required for protected folders. Remote clients without local process support cannot launch this stdio server.

### Moving from AppDab's embedded MCP beta

Before updating AppDab or switching clients, finish or reconcile any uncertain guarded writes through the old server. The old server used AppDab's app-group audit database; the replacement uses the CLI database. Existing records remain in their original store, and old confirmation fingerprints and idempotency keys are not transferable. Never repeat an uncertain mutation through the new server just because its previous receipt is unavailable.

Install or update AppDabCLI, replace the command pointing into `AppDab.app/Contents/Helpers/AppDabMCP.app` with the configuration above, and restart the MCP client. The tool names and arguments are unchanged. No API key migration is needed for the signed distribution.

## Build and test

Requires macOS 15 or later and a Swift 6.2.3 or later toolchain. Run these commands from the repository root:

```sh
swift build
swift test
swift run dab --help
# Configure a local MCP client to launch the built dab-mcp executable:
swift build --show-bin-path
```

The examples below use `dab` for an installed CLI. When running from source, use `swift run dab` instead.

## Accounts

The signed macOS package shares AppDab's API keys. Adding or removing an account affects both the CLI and AppDab.

Source builds (`swift build` or `swift run`) continue using the local macOS login Keychain under their own `AppDabCLI` service. They require no AppDab signing certificate or provisioning profile. These accounts remain separate from AppDab's credentials.

Release maintainers can follow [Signed CLI Distribution](Documentation/SignedDistribution.md) to build and verify signed packages and prepare Homebrew releases. Signing is not required to build, test, or use the CLI from source.

Add an API key from its downloaded `.p8` file:

```sh
swift run dab accounts add \
  --name "Example Team" \
  --key-id KEY_ID \
  --issuer-id ISSUER_ID \
  --private-key-file /path/to/AuthKey_KEY_ID.p8
```

Then list accounts and apps:

```sh
swift run dab accounts list
swift run dab apps list --account-id ACCOUNT_ID
```

Read versions and reviews with either text or `--format json` output:

```sh
swift run dab appVersion list --account-id ACCOUNT_ID --app-id APP_ID
swift run dab appVersion list --account-id ACCOUNT_ID --app-id APP_ID --platform iOS --limit 25
swift run dab appVersion get --account-id ACCOUNT_ID --app-id APP_ID --version-id VERSION_ID
swift run dab reviews get --account-id ACCOUNT_ID --review-id REVIEW_ID
```

Version list filters (`--platform`, `--state`, `--version`, and `--version-id`) can be repeated. State values use App Store Connect names such as `READY_FOR_DISTRIBUTION`. List output includes a next page command when more results are available.

CLI and MCP mutation previews and audit records are stored in `~/Library/Application Support/AppDabCLI/dab-audit.sqlite`.

## TestFlight builds and feedback

```sh
dab builds list --account-id ACCOUNT_ID --app-id APP_ID --sort version
dab builds get --account-id ACCOUNT_ID --build-id BUILD_ID
dab testflight feedback list --account-id ACCOUNT_ID --app-id APP_ID
dab testflight feedback get --account-id ACCOUNT_ID --submission-id SUBMISSION_ID
dab testflight crashes list --account-id ACCOUNT_ID --app-id APP_ID
dab testflight crashes get --account-id ACCOUNT_ID --app-id APP_ID --submission-id SUBMISSION_ID
dab testflight crashes log --account-id ACCOUNT_ID --app-id APP_ID --submission-id SUBMISSION_ID
```

Builds are ordered by newest upload by default. Use `--sort version` for descending prerelease versions and build numbers. Pass `--format json` to get structured build details, submission metadata, or crash log text.

## Beta groups and TestFlight writes

List beta groups for an app or inspect one group:

```sh
dab betaGroups list --account-id ACCOUNT_ID --app-id APP_ID
dab betaGroups get --account-id ACCOUNT_ID --beta-group-id GROUP_ID
```

These commands use guarded previews. In an interactive terminal, `dab` asks for confirmation. In scripts, run with `--preview`, then use the displayed `--confirm` fingerprint and a unique `--idempotency-key` to commit. If the outcome is uncertain, repeat the command with `--reconcile` and the same fingerprint and key.

```sh
dab builds addTester --account-id ACCOUNT_ID --build-id BUILD_ID --tester-id TESTER_ID
dab builds removeTester --account-id ACCOUNT_ID --build-id BUILD_ID --tester-id TESTER_ID
dab builds addBetaGroup --account-id ACCOUNT_ID --build-id BUILD_ID --beta-group-id GROUP_ID
dab builds removeBetaGroup --account-id ACCOUNT_ID --build-id BUILD_ID --beta-group-id GROUP_ID
dab builds submitForBetaReview --account-id ACCOUNT_ID --build-id BUILD_ID --no-auto-notify
dab builds expire --account-id ACCOUNT_ID --build-id BUILD_ID
dab betaGroups create --account-id ACCOUNT_ID --app-id APP_ID --name "Early Access" --internal
dab betaGroups update --account-id ACCOUNT_ID --beta-group-id GROUP_ID --feedback-enabled false
dab betaGroups addBuild --account-id ACCOUNT_ID --beta-group-id GROUP_ID --build-id BUILD_ID
dab betaGroups removeBuild --account-id ACCOUNT_ID --beta-group-id GROUP_ID --build-id BUILD_ID
dab betaGroups addTester --account-id ACCOUNT_ID --beta-group-id GROUP_ID --tester-id TESTER_ID
dab betaGroups removeTester --account-id ACCOUNT_ID --beta-group-id GROUP_ID --tester-id TESTER_ID
dab betaGroups delete --account-id ACCOUNT_ID --beta-group-id GROUP_ID
```

Beta review submission enables automatic tester notification by default. Use `--no-auto-notify` to disable it.

## Beta tester invitations

Choose one scope when listing testers and one destination when inviting them:

```sh
dab betaTesters list --account-id ACCOUNT_ID --app-id APP_ID
dab betaTesters list --account-id ACCOUNT_ID --beta-group-id GROUP_ID
dab betaTesters invite --account-id ACCOUNT_ID --email tester@example.com --beta-group-id GROUP_ID
dab betaTesters sendInvitation --account-id ACCOUNT_ID --app-id APP_ID --tester-id TESTER_ID
```

## Build export compliance

Provide every compliance answer explicitly. When documents are required, include the purpose and a PDF or ZIP path:

```sh
dab builds setExportCompliance --account-id ACCOUNT_ID --app-id APP_ID --build-id BUILD_ID \
  --needs-documents true --available-on-french-store true \
  --contains-proprietary-cryptography false --contains-third-party-cryptography true \
  --purpose "Encryption for account security" --document-path ./compliance.pdf
```

## Beta build localization

Update a build localization's What to Test text with its localization identifier:

```sh
dab betaBuildLocalizations update --account-id ACCOUNT_ID --localization-id LOCALIZATION_ID --whats-new "Test the new flow"
```

## Beta app testing settings

Use `betaAppTesting` for app level TestFlight localizations, review details, and the license agreement:

```sh
dab betaAppTesting listLocalizations --account-id ACCOUNT_ID --app-id APP_ID
dab betaAppTesting createLocalization --account-id ACCOUNT_ID --app-id APP_ID --locale en-US
dab betaAppTesting updateLocalization --account-id ACCOUNT_ID --app-id APP_ID --localization-id LOCALIZATION_ID \
  --description "Try the new flow" --feedback-email beta@example.com \
  --marketing-url https://example.com --privacy-policy-url https://example.com/privacy \
  --tvos-privacy-policy "Privacy policy text"
dab betaAppTesting deleteLocalization --account-id ACCOUNT_ID --app-id APP_ID --localization-id LOCALIZATION_ID
dab betaAppTesting getReviewDetail --account-id ACCOUNT_ID --app-id APP_ID
dab betaAppTesting updateReviewDetail --help
dab betaAppTesting getLicenseAgreement --account-id ACCOUNT_ID --app-id APP_ID
dab betaAppTesting updateLicenseAgreement --account-id ACCOUNT_ID --app-id APP_ID --agreement-text "Terms"
```

The localization and review detail updates require their complete field sets. Use `--help` on either update command to see every required option.

## Screenshots and app previews

Both `screenshots` and `appPreviews` operate on an existing App Store version localization. Start with `list` to see placement IDs and processing states. Add `--requirements` to see valid placement groups and Apple's media requirements.

```sh
dab screenshots list --account-id ACCOUNT --version-id VERSION --locale en-US
dab screenshots get --account-id ACCOUNT --version-id VERSION --locale en-US --placement-id PLACEMENT
dab screenshots upload --account-id ACCOUNT --version-id VERSION --locale en-US --placement-group GROUP --file ./screen.png --preview
dab appPreviews upload --account-id ACCOUNT --version-id VERSION --locale en-US --placement-group GROUP --file ./preview.mov --preview-frame-time-code 00:00:01:00 --wait --timeout 300 --preview
dab screenshots download --account-id ACCOUNT --version-id VERSION --locale en-US --placement-id PLACEMENT --destination ./download.png
dab screenshots remove --account-id ACCOUNT --version-id VERSION --locale en-US --placement-id PLACEMENT --preview
dab screenshots reorder --account-id ACCOUNT --version-id VERSION --locale en-US --placement-group GROUP --placement-ids SECOND FIRST THIRD --preview
```

The same six commands are available for `appPreviews`. Text output shows a table under each device profile, with placement order, IDs, filenames, and states, and includes media requirements only when requested with `--requirements`. Long filenames are shortened in the list; use `get --placement-id PLACEMENT` for the full filename and asset details. Add `--format json` for complete structured output. `list` accepts an optional `--placement-group` filter. Ordering requires every placement in that group exactly once. Removal detaches a placement without deleting the underlying reusable asset. Downloads require a new destination file and fail if Apple has not yet supplied downloadable media. Apple may provide an HLS playlist for an app preview; use a `.m3u8` destination in that case. The playlist streams from Apple and requires Internet access for playback.

Upload, remove, and reorder show a preview. Downloads run directly without confirmation. To commit a remote change, repeat the exact command without `--preview`, adding `--confirm FINGERPRINT --idempotency-key UNIQUE_KEY` from the preview. Interactive text sessions can confirm directly. Upload normally finishes after transfer completion and placement creation; `--wait` also waits for processing and, for app previews, download availability, up to `--timeout` seconds.

If an upload is interrupted, repeat the original command with the same confirmation fingerprint and idempotency key and add `--reconcile`. Durable checkpoints resume a known asset and reconcile placement creation. A crash or lost response before the asset ID was recorded remains unresolved to avoid duplicate uploads. Inspect App Store Connect before starting a new operation in that case. Failed uploads never automatically delete assets. Keep the original local file unchanged until recovery finishes.

For example, recover an interrupted preview upload using the same options, fingerprint, and key as the original commit:

```sh
dab appPreviews upload --account-id ACCOUNT --version-id VERSION --locale en-US --placement-group GROUP --file ./preview.mov --preview-frame-time-code 00:00:01:00 --wait --timeout 300 --confirm FINGERPRINT --idempotency-key UPLOAD_KEY --reconcile
```

## Xcode Cloud

```sh
dab xcodeCloud listWorkflows --account-id ACCOUNT_ID --app-id APP_ID
dab xcodeCloud getWorkflow --account-id ACCOUNT_ID --workflow-id WORKFLOW_ID
dab xcodeCloud listGitReferences --account-id ACCOUNT_ID --repository-id REPOSITORY_ID
dab xcodeCloud startBuild --account-id ACCOUNT_ID --workflow-id WORKFLOW_ID --source-branch-or-tag-id GIT_REFERENCE_ID --clean
dab xcodeCloud getBuild --account-id ACCOUNT_ID --build-run-id BUILD_RUN_ID
```

Use the workflow's repository ID to list branches and tags. Pass the resulting
Git reference ID to `startBuild` or omit it to use the default source. Omit
`--clean` to use the workflow setting, or pass `--no-clean` to override it.
Each `startBuild` call queues a build immediately and returns the build run ID
for `getBuild`. When following a list cursor with `--cursor`, pass the same
`--limit` as the previous page. All five commands support `--format json`.
