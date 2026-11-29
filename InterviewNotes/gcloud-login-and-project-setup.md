# gcloud: log in and set up a project

Commands are for Command Prompt on Windows. Replace `PROJECT_ID` with your own.

## Before you start (browser)
- Create the project in the Google Cloud console.
- Link a billing account to it.
- Create a budget alert. It only warns you; it does not stop spending.

## 1. Install
```bat
winget install --id Google.CloudSDK
```
Open a new terminal, then check:
```bat
gcloud --version
```

## 2. Log in
```bat
gcloud auth login
gcloud auth list
```

## 3. Select the project
```bat
gcloud projects list
gcloud config set project PROJECT_ID
gcloud projects describe PROJECT_ID
```

## 4. Set the default region
`asia-south1` is Mumbai.
```bat
gcloud config set run/region asia-south1
gcloud config set artifacts/location asia-south1
gcloud config list
```

## 5. Enable APIs
Services are off in a new project. Enable each one when you need it.
```bat
gcloud services enable sqladmin.googleapis.com
gcloud services list --enabled
```

## Interview points
- **Project:** the container for resources, permissions and billing.
- **Project ID vs name:** commands use the ID, which is globally unique.
- **Region:** where resources run. Keep the app and database in the same one.
- **`gcloud auth login`** signs in the `gcloud` command.
  **`gcloud auth application-default login`** gives credentials to programs on your machine.
