#!/usr/bin/env bash
set -euo pipefail

if [ -n "${ANDROID_SDK_ROOT:-}" ]; then
  ANDROID_SDK_ROOT="$ANDROID_SDK_ROOT"
elif [ -d "$HOME/Android/Sdk" ]; then
  ANDROID_SDK_ROOT="$HOME/Android/Sdk"
elif [ -d "$HOME/android-sdk" ]; then
  ANDROID_SDK_ROOT="$HOME/android-sdk"
else
  ANDROID_SDK_ROOT="$HOME/Android/Sdk"
fi
ANDROID_HOME="$ANDROID_SDK_ROOT"
CMDLINE_TOOLS_URL="${CMDLINE_TOOLS_URL:-https://dl.google.com/android/repository/commandlinetools-linux-14742923_latest.zip}"
CMDLINE_TOOLS_SHA1="${CMDLINE_TOOLS_SHA1:-48833c34b761c10cb20bcd16582129395d121b27}"
API_LEVEL="${API_LEVEL:-35}"
BUILD_TOOLS_VERSION="${BUILD_TOOLS_VERSION:-35.0.0}"
AVD_NAME="${AVD_NAME:-test_avd}"

ARCH="$(uname -m)"
case "$ARCH" in
  x86_64|amd64) ABI="x86_64" ;;
  aarch64|arm64) ABI="arm64-v8a" ;;
  *)
    echo "Unsupported CPU architecture for Android emulator: $ARCH"
    exit 1
    ;;
esac

SYSTEM_IMAGE="system-images;android-${API_LEVEL};google_apis;${ABI}"

echo "Installing required OS packages only (from signed apt repositories)..."
sudo apt-get update
sudo apt-get install -y --no-install-recommends \
  ca-certificates \
  unzip \
  wget \
  openjdk-17-jdk \
  libxcb-cursor0

mkdir -p "$ANDROID_SDK_ROOT/cmdline-tools"

if [ ! -x "$ANDROID_SDK_ROOT/cmdline-tools/latest/bin/sdkmanager" ]; then
  echo "Installing Android command-line tools..."
  TMP_ZIP="$(mktemp -u /tmp/cmdline-tools-XXXXXX.zip)"
  wget -O "$TMP_ZIP" "$CMDLINE_TOOLS_URL"
  DOWNLOADED_SHA1="$(sha1sum "$TMP_ZIP" | awk '{print $1}')"
  if [ "$DOWNLOADED_SHA1" != "$CMDLINE_TOOLS_SHA1" ]; then
    echo "Checksum verification failed for Android command-line tools."
    echo "Expected: $CMDLINE_TOOLS_SHA1"
    echo "Actual:   $DOWNLOADED_SHA1"
    rm -f "$TMP_ZIP"
    exit 1
  fi
  rm -rf "$ANDROID_SDK_ROOT/cmdline-tools/latest"
  unzip -q "$TMP_ZIP" -d "$ANDROID_SDK_ROOT/cmdline-tools"
  rm -f "$TMP_ZIP"
  mv "$ANDROID_SDK_ROOT/cmdline-tools/cmdline-tools" "$ANDROID_SDK_ROOT/cmdline-tools/latest"
fi

export JAVA_HOME="$(dirname "$(dirname "$(readlink -f "$(which java)")")")"
export ANDROID_SDK_ROOT
export ANDROID_HOME
export PATH="$PATH:$ANDROID_SDK_ROOT/cmdline-tools/latest/bin:$ANDROID_SDK_ROOT/platform-tools:$ANDROID_SDK_ROOT/emulator"

if ! grep -q "### ANDROID SDK (managed by setup_android_sdk.sh) ###" "$HOME/.bashrc"; then
  cat >> "$HOME/.bashrc" <<'EOF'

### ANDROID SDK (managed by setup_android_sdk.sh) ###
export JAVA_HOME="$(dirname "$(dirname "$(readlink -f "$(which java)")")")"
if [ -d "$HOME/Android/Sdk" ]; then
  export ANDROID_SDK_ROOT="$HOME/Android/Sdk"
elif [ -d "$HOME/android-sdk" ]; then
  export ANDROID_SDK_ROOT="$HOME/android-sdk"
fi
export ANDROID_HOME="$ANDROID_SDK_ROOT"
export ANDROID_AVD_HOME="$HOME/.android/avd"
export PATH="$PATH:$ANDROID_SDK_ROOT/cmdline-tools/latest/bin:$ANDROID_SDK_ROOT/platform-tools:$ANDROID_SDK_ROOT/emulator"
### END ANDROID SDK ###
EOF
fi

echo "Accepting Android SDK licenses..."
yes | sdkmanager --sdk_root="$ANDROID_SDK_ROOT" --licenses >/dev/null

echo "Installing SDK components..."
sdkmanager --sdk_root="$ANDROID_SDK_ROOT" --install \
  "platform-tools" \
  "platforms;android-${API_LEVEL}" \
  "build-tools;${BUILD_TOOLS_VERSION}" \
  "emulator" \
  "$SYSTEM_IMAGE"

echo "Ensuring user has KVM access (for hardware acceleration when available)..."
if getent group kvm >/dev/null; then
  sudo usermod -aG kvm "$USER" || true
fi

echo "Creating AVD (${AVD_NAME}) if needed..."
if ! avdmanager list avd | grep -q "Name: ${AVD_NAME}$"; then
  echo "no" | avdmanager create avd --force -n "$AVD_NAME" -k "$SYSTEM_IMAGE"
else
  echo "AVD ${AVD_NAME} already exists."
fi

echo
echo "Done."
echo "Run this once in your shell to load env vars now:"
echo "  source ~/.bashrc"
echo
echo "Start emulator with:"
echo "  emulator -avd ${AVD_NAME}"
echo
echo "Note: if KVM group membership was just added, log out/in once for hardware acceleration."