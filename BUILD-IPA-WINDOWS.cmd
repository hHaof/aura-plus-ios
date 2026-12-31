@echo off
setlocal
cd /d "%~dp0"
echo.
echo AURA+ iOS - build IPA on a GitHub macOS runner
echo This creates a PRIVATE GitHub repository containing this source code.
echo It never uploads an Apple ID, certificate, or your app's personal progress.
echo GitHub Actions usage may count toward your account's quota or billing.
echo.
where git >nul 2>&1 || (
  echo Please install Git for Windows: https://git-scm.com/download/win
  pause
  exit /b 1
)
where gh >nul 2>&1 || (
  echo Please install GitHub CLI: https://cli.github.com/
  pause
  exit /b 1
)
if exist ".git" (
  echo This project is already a Git repository. To avoid duplicate upload, stopping.
  echo Open its GitHub repository and run Actions - Build AURA+ IPA.
  pause
  exit /b 1
)
choice /C YN /M "Create a private GitHub repository and start the build"
if errorlevel 2 exit /b 0
gh auth status --hostname github.com >nul 2>&1
if errorlevel 1 (
  gh auth login --hostname github.com --web --git-protocol https --scopes workflow
  if errorlevel 1 goto fail
)
gh auth setup-git --hostname github.com
if errorlevel 1 goto fail
for /f "delims=" %%a in ('gh api user --jq .login') do set "LOGIN=%%a"
if not defined LOGIN goto fail
for /f "delims=" %%a in ('gh api user --jq .id') do set "USERID=%%a"
if not defined USERID goto fail
for /f "delims=" %%a in ('powershell -NoProfile -Command "Get-Date -Format yyyyMMdd-HHmmss"') do set "STAMP=%%a"
set "REPONAME=aura-plus-ios-%STAMP%"
git init -b main
if errorlevel 1 goto fail
git config user.name "%LOGIN%"
git config user.email "%USERID%+%LOGIN%@users.noreply.github.com"
git add .
if errorlevel 1 goto fail
git commit -m "Build AURA+ iOS"
if errorlevel 1 goto fail
gh repo create "%LOGIN%/%REPONAME%" --private --source=. --remote=origin --push
if errorlevel 1 goto fail
echo.
echo Source uploaded to a private repository. Workflow starts on push to main.
echo Open Actions and select the latest Build AURA+ IPA run.
echo When green, download AURA-plus-IPA-unsigned from Artifacts and unzip it.
start "" "https://github.com/%LOGIN%/%REPONAME%/actions"
pause
exit /b 0
:fail
echo.
echo Build setup stopped. Read the error above.
echo If GitHub rejected a workflow permission, run:
echo gh auth refresh --hostname github.com --scopes workflow
echo If repository creation already succeeded, do not create another repository.
echo Ask ChatGPT for help with the error shown.
pause
exit /b 1
