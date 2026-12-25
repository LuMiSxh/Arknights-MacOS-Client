# SPDX-License-Identifier: MPL-2.0

set shell := ["bash", "-euo", "pipefail", "-c"]

uv := "uv run --locked --no-dev"
uv_dev := "uv run --locked"
uv_packaging := "uv run --locked --no-dev --group packaging"
just := quote(just_executable()) + " --justfile " + quote(justfile())

# List the available commands.
default:
    @just --list

# Run the focused isolated debug simulator for safe launcher UI states. Pass `--lang CODE` (e.g. `zh-Hans` or `pseudo`) to test a locale.
[group('Development')]
[positional-arguments]
preview *args:
    #!/usr/bin/env bash
    set -euo pipefail
    binary_dir="$({{ uv }} scripts/swift_build.py --configuration debug --show-bin-path)"
    {{ uv }} scripts/stage_preview.py "$binary_dir"
    extra=()
    pass=()
    while (($#)); do
        case "$1" in
            --lang)
                shift
                lang="${1:?--lang requires a language code (e.g. zh-Hans or pseudo)}"
                if [[ $lang == "pseudo" ]]; then lang="en-XA"; fi
                extra+=(-AppleLanguages "($lang)")
                ;;
            --lang=*)
                lang="${1#--lang=}"
                if [[ $lang == "pseudo" ]]; then lang="en-XA"; fi
                extra+=(-AppleLanguages "($lang)")
                ;;
            *)
                pass+=("$1")
                ;;
        esac
        shift || true
    done
    "$binary_dir/$({{ uv }} scripts/project_cli.py executable-name)" --developer-preview ${extra[@]+"${extra[@]}"} ${pass[@]+"${pass[@]}"}

# Manage localization catalogs: extract, export LANG, import LANG FILE, status, or check.
[group('Development')]
[positional-arguments]
l10n *args:
    {{ uv_dev }} scripts/l10n.py "$@"

# Start the local documentation website.
[group('Development')]
web:
    cd web && exec pnpm dev

# Check core sources (default: all) or one of swift, scripts, shim, web. shim also compiles the compatibility shims.
[group('Checks')]
check target='all':
    #!/usr/bin/env bash
    set -euo pipefail
    check_swift() {
        find Sources Tests -name '*.swift' -print0 | xargs -0 swift format lint --configuration .swift-format --strict
        {{ just }} swift-tests unit
    }
    check_scripts() {
        {{ uv_dev }} ruff check scripts
        {{ uv_dev }} ruff format --check scripts
        {{ uv_dev }} actionlint .github/workflows/*.yml
        {{ uv_dev }} pytest -q
    }
    check_shim() {
        find RuntimeSupport \( -name '*.c' -o -name '*.h' -o -name '*.m' \) -print0 | xargs -0 xcrun clang-format --dry-run --Werror
        (
            scratch="$(mktemp -d "${TMPDIR:-/tmp}/arknights-shims-XXXXXX")"
            trap 'rm -rf "$scratch"' EXIT
            {{ uv_packaging }} scripts/build_compatibility.py --output "$scratch"
        )
    }
    check_web() {
        (cd web && pnpm check && pnpm format:check)
    }
    target={{ quote(target) }}
    for name in $([[ $target == all ]] && echo scripts shim swift || echo "$target"); do
        [[ $name =~ ^(swift|scripts|shim|web)$ ]] || { echo "unknown target: $name; use all, swift, scripts, shim, or web" >&2; exit 2; }
        "check_$name"
    done
    echo "check complete ($target)"

# Format core sources (default: all) or one of swift, scripts, shim, web.
[group('Checks')]
format target='all':
    #!/usr/bin/env bash
    set -euo pipefail
    format_swift() {
        find Sources Tests -name '*.swift' -print0 | xargs -0 swift format format --configuration .swift-format --in-place
    }
    format_scripts() {
        {{ uv_dev }} ruff format scripts
    }
    format_shim() {
        find RuntimeSupport \( -name '*.c' -o -name '*.h' -o -name '*.m' \) -print0 | xargs -0 xcrun clang-format -i
    }
    format_web() {
        (cd web && pnpm format)
    }
    target={{ quote(target) }}
    for name in $([[ $target == all ]] && echo swift scripts shim || echo "$target"); do
        [[ $name =~ ^(swift|scripts|shim|web)$ ]] || { echo "unknown target: $name; use all, swift, scripts, shim, or web" >&2; exit 2; }
        "format_$name"
    done
    echo "format complete ($target)"

# Format, then check core sources (default: all) or one of swift, scripts, shim, web.
[group('Checks')]
fix target='all':
    {{ just }} format {{ quote(target) }}
    {{ just }} check {{ quote(target) }}

# Regenerate the files built from scripts/config/support-codes.json and the license inventory.
[group('Checks')]
generate:
    {{ uv }} scripts/support_codes.py
    {{ uv }} scripts/licenses.py

# Build the Apple Silicon release binary.
[group('Checks')]
build:
    {{ uv }} scripts/swift_build.py --configuration release

# Run deterministic onboarding, API, installer, and persistence workflows without public network access.
[group('Checks')]
integration: (swift-tests 'integration')

# Run unit tests whose identifier matches FILTER (a regex inside the unit target).
[group('Checks')]
test filter: (swift-tests 'unit' filter)

# Run read-only contracts against live Yostar and Gryphline services; never part of normal source checks.
[group('Checks')]
live-contracts: (swift-tests 'live')

# Run scripts/benchmark.py with its sample, compare, or export subcommand and flags, for example: just benchmark sample CASE --seconds 30.
[group('Benchmarks')]
[positional-arguments]
benchmark *args:
    {{ uv }} scripts/benchmark.py "$@"

# Build, then run one Swift test level (unit, integration, live) with isolated HOME and TMPDIR; only live may use the network.
[private]
swift-tests level filter='':
    #!/usr/bin/env bash
    set -euo pipefail
    level={{ quote(level) }}
    filter={{ quote(filter) }}
    integration=ArknightsClientIntegrationTests
    live=ArknightsClientLiveContractTests
    gate=""
    case "$level" in
        unit)
            targets="$({{ uv }} scripts/project_cli.py test-targets | grep -E 'Tests$' | grep -vxE "$integration|$live" | paste -sd'|' -)"
            ;;
        integration)
            targets="$integration"
            gate=ARKNIGHTS_CLIENT_INTEGRATION_TESTS=RUN_DETERMINISTIC_INTEGRATION_TESTS
            ;;
        live)
            targets="$live"
            gate=ARKNIGHTS_CLIENT_LIVE_CONTRACT_TESTS=RUN_YOSTAR_PUBLIC_NETWORK_SMOKE_TESTS
            ;;
        *) echo "unknown test level: $level" >&2; exit 2 ;;
    esac
    [[ -n $targets ]] || { echo "no test targets declared for $level in Package.swift" >&2; exit 1; }
    expression="^($targets)\\."
    [[ -z $filter ]] || expression+=".*$filter"
    read -ra architectures <<<"$({{ uv }} scripts/project_cli.py swift-architecture-arguments)"
    swift build -q --build-tests "${architectures[@]}"
    listing="$(swift test list --skip-build --disable-sandbox --disable-automatic-resolution "${architectures[@]}")"
    count="$(grep -cE "$expression" <<<"$listing" || true)"
    if [[ $count -eq 0 ]]; then
        echo "Swift $level tests: no tests match ${filter:-$targets}" >&2
        exit 1
    fi
    scratch="$(mktemp -d "${TMPDIR:-/tmp}/arknights-$level-tests-XXXXXX")"
    trap 'rm -rf "$scratch"' EXIT
    mkdir "$scratch/home" "$scratch/tmp"
    run=(env HOME="$scratch/home" CFFIXED_USER_HOME="$scratch/home" TMPDIR="$scratch/tmp/" $gate
        swift test -q --disable-xctest --skip-build --disable-sandbox --disable-automatic-resolution
        --filter "$expression" "${architectures[@]}")
    if [[ $level == live ]]; then
        "${run[@]}"
    else
        /usr/bin/sandbox-exec -p '(version 1) (allow default) (deny network*)' "${run[@]}"
    fi
    echo "Swift $level tests passed ($count tests)"

# Run deterministic validation, integration tests, and build the release binary.
[group('Checks')]
ci: check integration build

# Download the pinned runtime for a lane (--architecture), pin both lanes of a release with update, or verify the pin with check.
[group('Runtime')]
runtime action='download' *arguments:
    #!/usr/bin/env bash
    set -euo pipefail
    action={{ quote(action) }}
    set -- {{ arguments }}
    case "$action" in
        download) exec {{ uv }} scripts/download_runtime.py "$@" ;;
        check) exec {{ uv }} scripts/update_runtime.py --check ;;
        update)
            # Accept `just runtime update TAG` as well as the script's `--tag TAG`.
            if [[ $# -gt 0 && $1 != -* ]]; then set -- --tag "$@"; fi
            exec {{ uv }} scripts/update_runtime.py "$@"
            ;;
        *) echo "unknown action: $action; use download, update, or check" >&2; exit 2 ;;
    esac

# Build the local development application bundle (with DEV badge and isolated data); pass `run` first to open it. Pass `--profile release` for a release-identity bundle.
[group('Packaging')]
[positional-arguments]
app *arguments:
    #!/usr/bin/env bash
    set -euo pipefail
    open_after=false
    if [[ ${1:-} == "run" ]]; then open_after=true; shift; fi
    profile="dev"
    has_profile=false
    args=("$@")
    for ((i = 0; i < ${#args[@]}; i++)); do
        case "${args[$i]}" in
            --profile)
                has_profile=true
                if ((i + 1 < ${#args[@]})); then profile="${args[$((i + 1))]}"; fi
                ;;
            --profile=*)
                has_profile=true
                profile="${args[$i]#--profile=}"
                ;;
        esac
    done
    if ! $has_profile; then set -- --profile dev "$@"; fi
    {{ uv_packaging }} scripts/build_app.py "$@"
    if $open_after; then
        field="dev-app-bundle-name"
        if [[ $profile == "release" ]]; then field="app-bundle-name"; fi
        open "dist/$({{ uv }} scripts/project_cli.py "$field")"
    fi

# Build or publish a development build: dmg (default), app, run, publish, list, or prune.
[group('Packaging')]
[positional-arguments]
dev action='dmg' *arguments:
    #!/usr/bin/env bash
    set -euo pipefail
    action={{ quote(action) }}
    set -- {{ arguments }}
    case "$action" in
        dmg)
            exec {{ uv_packaging }} scripts/build_dmg.py --profile dev "$@"
            ;;
        app)
            exec {{ uv_packaging }} scripts/build_app.py --profile dev "$@"
            ;;
        run)
            {{ uv_packaging }} scripts/build_app.py --profile dev "$@"
            open "dist/$({{ uv }} scripts/project_cli.py dev-app-bundle-name)"
            ;;
        publish|list|prune)
            exec {{ uv_packaging }} scripts/publish_dev.py "$action" "$@"
            ;;
        *)
            echo "unknown dev action: $action; use dmg, app, run, publish, list, or prune" >&2
            exit 2
            ;;
    esac

# Build the distributable release disk image; pass `run` first to open it after building.
[group('Packaging')]
[positional-arguments]
dmg *arguments:
    #!/usr/bin/env bash
    set -euo pipefail
    open_after=false
    if [[ ${1:-} == "run" ]]; then open_after=true; shift; fi
    {{ uv_packaging }} scripts/build_dmg.py "$@"
    if $open_after; then open "dist/$({{ uv }} scripts/project_cli.py dmg-name)"; fi

# Regenerate the application icon assets; fails rather than shipping fallback assets.
[group('Packaging')]
icon:
    {{ uv }} scripts/generate_icon.py

# Prepare, replace, or remove a repository-hosted announcement (set/remove). Commit the change to main to publish or withdraw it.
[group('Owner')]
[positional-arguments]
announcement *args:
    {{ uv }} scripts/manage_announcements.py "$@"

# Trigger a draft release for the required X.Y.Z version (X.Y.Z-rc.N with channel canary). Pass minimum_build above a yanked build. Requires repository write access.
[group('Owner')]
[confirm("Trigger the draft release workflow on GitHub? [y/N]")]
release version minimum_build="0" channel="stable":
    #!/usr/bin/env bash
    set -euo pipefail
    die() { echo "$1" >&2; exit 1; }
    {{ uv }} scripts/release.py validate {{ quote(version) }} --channel {{ quote(channel) }}
    [[ -z "$(git status --porcelain)" ]] || die "the working tree must be clean"
    [[ "$(git branch --show-current)" == main ]] || die "releases must be triggered from main after the release branch is merged"
    git fetch --quiet
    upstream="$(git rev-parse --abbrev-ref '@{upstream}' 2>/dev/null)" || die "main has no upstream"
    [[ "$(git rev-parse HEAD)" == "$(git rev-parse "$upstream")" ]] || die "main must match $upstream"
    gh auth status >/dev/null
    gh workflow run release.yml --ref main --field version={{ quote(version) }} --field minimum_build={{ quote(minimum_build) }} --field channel={{ quote(channel) }}
    echo "Triggered draft release v"{{ quote(version) }}

# Show manual and Sparkle app-download statistics for published releases. Requires GitHub CLI access.
[group('Owner')]
stats:
    {{ uv }} scripts/release_statistics.py
