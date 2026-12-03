# MAK.AI

A Flutter AI chat app with configurable OpenAI-compatible API providers.

## Features
- Chat with compatible APIs such as Groq and OpenRouter
- Custom base URL and model name
- API key stored with flutter_secure_storage
- Dark interface and new-chat action

## Setup
1. Install Flutter.
2. Run `flutter pub get`.
3. Run `flutter run`.
4. Open API Settings and enter your provider base URL, model name, and API key.

Example configurations:
- Groq base URL: `https://api.groq.com/openai/v1`
- OpenRouter base URL: `https://openrouter.ai/api/v1`

Never commit API keys to GitHub. Add your own key inside the app settings.

## Build APK
Run:
```bash
flutter build apk --release
```

This is an initial version. Verify the selected provider's current model name and API requirements before use.
