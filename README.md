# WidgetBoard: Real-Time Android Home Screen Widget Dashboard with Flutter

WidgetBoard is a full-featured Flutter application integrated with native Android Home Screen Widgets. It provides glanceable real-time information—live weather data from Open-Meteo REST API and task counter updates—directly on the Android home launcher screen, complete with periodic WorkManager background updates and deep linking into the Flutter app.

---

## 🌟 Key Features

1. **Native Weather Widget (`WeatherWidgetProvider`)**
   - Renders live weather temperature fetched from Open-Meteo API (`https://api.open-meteo.com/v1/forecast`).
   - Deep-links directly to the in-app **Weather Details Screen** via URI scheme `widgetboard://weather`.

2. **Native Task Counter Widget (`TaskWidgetProvider`)**
   - Displays real-time pending task counts parsed from local storage and initial seed dataset `assets/tasks.json`.
   - Deep-links directly to the in-app **Task List Screen** via URI scheme `widgetboard://tasks`.

3. **Background Synchronization (`WorkManager`)**
   - Schedules periodic background updates every 15 minutes using Android WorkManager and a standalone Dart background isolate (`@pragma('vm:entry-point')`).

4. **Data Bridge (`home_widget`)**
   - Seamless key-value data synchronization between Dart code and Android native `SharedPreferences`.

---

## 🏗️ Architecture & Communication Flow

```
┌────────────────────────────────────────────────────────┐
│                   Android Home Screen                  │
│   ┌──────────────────────┐   ┌──────────────────────┐  │
│   │ Weather Widget (XML) │   │ Task Widget (XML)    │  │
│   └──────────┬───────────┘   └──────────┬───────────┘  │
└──────────────┼──────────────────────────┼──────────────┘
               │ Reads Shared Prefs       │ Reads Shared Prefs
               ▼                          ▼
┌────────────────────────────────────────────────────────┐
│           SharedPreferences / HomeWidget               │
│    (Keys: "temperature", "pending_task_count")         │
└──────────────────────▲─────────────────────────────────┘
                       │ HomeWidget.saveWidgetData
┌──────────────────────┴─────────────────────────────────┐
│                   Flutter Application                  │
│  ┌───────────────────────┐   ┌──────────────────────┐  │
│  │ WidgetUpdateService   │   │ WorkManager Task     │  │
│  │ (Open-Meteo REST API) │   │ (Periodic 15-min)   │  │
│  └───────────────────────┘   └──────────────────────┘  │
└────────────────────────────────────────────────────────┘
```

---

## 📁 Key File Locations

- **Native Layout XMLs:**
  - `android/app/src/main/res/layout/weather_widget_layout.xml`
  - `android/app/src/main/res/layout/task_counter_widget_layout.xml`
- **Widget Configuration Info XMLs:**
  - `android/app/src/main/res/xml/weather_widget_info.xml`
  - `android/app/src/main/res/xml/task_widget_info.xml`
- **Kotlin AppWidgetProviders:**
  - `android/app/src/main/kotlin/com/example/flutterandroidwidget/WeatherWidgetProvider.kt`
  - `android/app/src/main/kotlin/com/example/flutterandroidwidget/TaskWidgetProvider.kt`
- **Flutter Service & App Entry:**
  - `lib/services/widget_update_service.dart`
  - `lib/main.dart`
- **Seed Data:**
  - `assets/tasks.json`

---

## 🚀 Setup & Build Instructions

### Prerequisites
- Flutter SDK (`^3.10.8` or higher)
- Android SDK & Gradle

### Building the Release APK
To compile the production release APK:

```bash
flutter build apk --release
```

The compiled APK will be generated at:
`build/app/outputs/flutter-apk/app-release.apk`
