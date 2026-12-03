# ServiceLink

**ServiceLink** is a Flutter-based service marketplace application that connects customers with service providers. Customers can post service requests, receive bids, communicate with providers, and track their services. Providers can discover available jobs, submit bids, manage accepted jobs, and track their earnings.

## Features

### Customer
- Register and log in.
- Create service requests with descriptions and images.
- View bids received from service providers.
- Accept a provider's bid.
- Track service progress and updates.
- Communicate with service providers through chat.
- Delete their own service requests.
- Receive notifications and view notification history.

### Service Provider
- Register and log in.
- View available service requests.
- Submit bids on available jobs.
- Manage accepted jobs.
- View service status and updates.
- Track earnings from completed jobs.
- Communicate with customers.
- Receive notifications and view notification history.

### Additional Features
- Supabase authentication and database integration.
- Real-time updates.
- Push notification integration using Firebase Cloud Messaging.
- Location-based service request discovery.
- Service image uploads.
- Role-based customer and provider functionality.

## Technologies Used

| Technology | Purpose |
|---|---|
| Flutter | Mobile application development |
| Dart | Application programming language |
| Supabase | Backend, authentication and database |
| PostgreSQL | Database |
| Firebase Cloud Messaging | Push notifications |
| Firebase | Notification integration |

## UI/UX Design – Figma

The ServiceLink application UI/UX was designed using Figma, featuring 10 screens for the customer and service provider interfaces.

**Figma Design:** [View ServiceLink – 10 Screens](https://www.figma.com/design/2AxCLdvCmCWiBumBGy2WJx/ServiceLink-%E2%80%94-10-Screens?node-id=0-1&t=BjXfZqbO6oNHcH1u-1)

The Figma file contains the application screen designs and interface layouts.
## Project Structure

```text
servicelink/
├── android/
├── ios/
├── lib/
│   ├── screens/
│   ├── services/
│   ├── theme/
│   └── main.dart
├── supabase/
│   └── functions/
│       └── send-push-notification/
│           └── index.ts
├── test/
├── web/
├── windows/
├── linux/
├── macos/
├── screenshots/
├── pubspec.yaml
├── pubspec.lock
└── README.md
```

## Installation and Setup

### Requirements
- Flutter SDK
- Dart SDK
- Android Studio or another supported development environment
- A Supabase project
- Firebase project configuration for push notifications

### 1. Clone the repository

```bash
git clone YOUR_GITHUB_REPOSITORY_URL
cd servicelink
```

### 2. Install dependencies

```bash
flutter pub get
```

### 3. Configure Firebase

Add your own Firebase Android configuration file:

```text
android/app/google-services.json
```

This configuration file is intentionally excluded from the public repository.

### 4. Configure Supabase

Set up your own Supabase project and configure the required project URL and publishable/anon key in the application's configuration.

Create the required database tables, relationships