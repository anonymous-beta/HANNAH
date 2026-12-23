
# HANNAH

**A universal, user-configured AI client for Android and iOS.**

HANNAH lets you bring your own API credentials, connect supported AI providers, configure system instructions and chat from one carefully designed interface.

## Current foundation

- Flutter / Dart application for Android and iOS.
- OpenAI-compatible Chat Completions adapter.
- Anthropic Messages adapter.
- Google Gemini generateContent adapter.
- Custom OpenAI-compatible API endpoints.
- Real connectivity tests.
- Secure local API credential storage.
- Local conversation history.
- Editable system prompts.
- Markdown assistant responses.
- Image attachments for compatible vision endpoints.
- Python launcher-icon generator.
- GitHub Actions Android APK/AAB builds.
- GitHub Actions iOS unsigned builds.

## Provider compatibility

Not every AI provider supports the same API formats or media.

The initial implementation supports:

- OpenAI-compatible text chat.
- Anthropic Messages text chat.
- Gemini text chat.
- Image data URLs for compatible OpenAI-style vision models.

Video, audio, provider-specific document uploads, streaming, tool calling and model discovery are planned extensions.

## Installation

Install Flutter stable.

Then run:

```bash
flutter create --platforms=android,ios --org com.anonymousbeta .
python3 -m pip install Pillow
python3 scripts/generate_icons.py
flutter pub get
flutter analyze
flutter test
```

## Android

```bash
flutter build apk --release
flutter build appbundle --release
```

## iOS

On macOS:

```bash
flutter build ios --release --no-codesign
```

App Store and TestFlight distribution requires Apple signing credentials and provisioning.

## Security

- API keys use platform secure storage.
- Chat history is stored locally.
- Messages are transmitted to the selected AI provider.
- Provider data retention is subject to that provider's policies.
- Never commit API keys or signing credentials.

## Project

Created by **Anonymous-beta**.
