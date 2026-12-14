#!/usr/bin/env bash
# Builds a Linux x64 tarball that extracts over a prefix (~/.local, say): the desktop app and the furiten CLI in bin/
# (the CLI starts the app beside it), the built web app in share/furiten/web (for web access), a desktop entry and
# the icons.
#
#   apps/desktop/scripts/bundle-linux.sh
#   tar -xzf apps/desktop/target/release/bundle/linux/Furiten-<version>-linux-x64.tar.gz -C ~/.local --strip-components=1
#   ~/.local/bin/furiten-desktop
#
# FURITEN_CHANNEL=dev builds Furiten Dev (its own library in ~/.local/share/furiten-dev, the blueprint icon). As with
# bundle.sh, FURITEN_RELEASE_CHANNEL is set only by the Release workflow. Prints the tarball's path last.
set -euo pipefail

desktop="$(cd "$(dirname "$0")/.." && pwd)"
root="$(cd "$desktop/../.." && pwd)"
out="$desktop/target/release/bundle/linux"
channel="${FURITEN_CHANNEL:-production}"
case "$channel" in
  production)
    app_name=Furiten
    app_id=co.anomaly.furiten
    icon=icon
    env_args=()
    ;;
  dev)
    app_name="Furiten Dev"
    app_id=co.anomaly.furiten.dev
    icon=icon-dev
    env_args=(--config "env.FURITEN_CHANNEL='dev'")
    ;;
  *)
    echo "FURITEN_CHANNEL must be dev or production, not $channel." >&2
    exit 2
    ;;
esac
case "${FURITEN_RELEASE_CHANNEL:-}" in
  "") ;;
  stable|dev) env_args+=(--config "env.FURITEN_RELEASE_CHANNEL='$FURITEN_RELEASE_CHANNEL'") ;;
  *)
    echo "FURITEN_RELEASE_CHANNEL must be stable or dev, not $FURITEN_RELEASE_CHANNEL." >&2
    exit 2
    ;;
esac

package_id="$(cargo pkgid --manifest-path "$desktop/Cargo.toml" -p furiten-desktop)"
version="${package_id##*[@#]}"
echo "Building $app_name $version for Linux..." >&2

(cd "$root/apps/web" && bun run build >&2)
cargo build --release --locked --manifest-path "$desktop/Cargo.toml" -p furiten-desktop "${env_args[@]}" >&2
cargo build --release --locked --manifest-path "$root/Cargo.toml" -p furiten "${env_args[@]}" >&2

stage_name="${app_name// /-}-$version-linux-x64"
stage="$out/$stage_name"
rm -rf "$out"
mkdir -p "$stage/bin" "$stage/share/furiten" "$stage/share/applications" \
  "$stage/share/icons/hicolor/256x256/apps" "$stage/share/icons/hicolor/512x512/apps"
install -m 0755 "$desktop/target/release/furiten-desktop" "$root/target/release/furiten" "$stage/bin/"
strip "$stage/bin/furiten-desktop" "$stage/bin/furiten"
cp -R "$root/apps/web/dist" "$stage/share/furiten/web"
install -m 0644 "$desktop/assets/$icon-256.png" "$stage/share/icons/hicolor/256x256/apps/$app_id.png"
install -m 0644 "$desktop/assets/$icon-512.png" "$stage/share/icons/hicolor/512x512/apps/$app_id.png"
cat > "$stage/share/applications/$app_id.desktop" <<EOF
[Desktop Entry]
Type=Application
Version=1.0
Name=$app_name
GenericName=Flashcards
Comment=Spaced-repetition flashcards written in Markdown
Exec=furiten-desktop
TryExec=furiten-desktop
Icon=$app_id
Terminal=false
Categories=Education;Office;
Keywords=flashcards;spaced repetition;markdown;
StartupNotify=true
EOF

archive="$out/$stage_name.tar.gz"
tar -czf "$archive" -C "$out" "$stage_name"
echo "Built $archive" >&2
echo "$archive"
