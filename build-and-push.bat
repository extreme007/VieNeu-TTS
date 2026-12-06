@echo off
setlocal EnableExtensions

:: ============================================================================
::  Build + push image VieNeu-TTS (CPU / ONNX Runtime) lên registry riêng
::  140.245.102.163:5000, cho server ARM64 (Oracle Ampere) chạy aaPanel.
::
::  Cách dùng:
::    build-and-push.bat            -> tag :latest và :<version trong pyproject.toml>
::    build-and-push.bat 3.8.6-r2   -> tag :latest và :3.8.6-r2
::
::  Một image chứa cả Web UI (Gradio, cổng 7860) lẫn API OpenAI-compatible
::  (apps.openai_speech, cổng 8000); chọn bằng "command" trong docker compose,
::  xem docker/docker-compose.aapanel.yml.
:: ============================================================================

:: File .bat nằm ở gốc repo, đó cũng là build context
cd /d "%~dp0"

set "REGISTRY=140.245.102.163:5000"
set "REPOSITORY=extreme007/vieneu-tts"
set "PLATFORM=linux/arm64"
set "DOCKERFILE=docker/Dockerfile.cpu"
:: Builder buildx (driver docker-container) được phép push qua HTTP tới registry
set "BUILDER=arm64-insecure"

set "IMAGE=%REGISTRY%/%REPOSITORY%"

:: Tag phiên bản: tham số đầu tiên, nếu không có thì lấy version trong pyproject.toml
set "VERSION=%~1"
if not defined VERSION for /f "tokens=3" %%v in ('findstr /b /c:"version = " pyproject.toml') do set "VERSION=%%~v"
if not defined VERSION set "VERSION=dev"

echo ========================================================
echo Working Directory : %cd%
echo Dockerfile        : %DOCKERFILE%
echo Target Images     : %IMAGE%:latest
echo                     %IMAGE%:%VERSION%
echo Platform          : %PLATFORM%
echo Builder           : %BUILDER%
echo ========================================================
echo.

:: Docker Desktop phải đang chạy
docker info >nul 2>&1
if errorlevel 1 (
  echo [ERROR] Docker is not running. Start Docker Desktop and try again.
  goto :fail
)

:: Tạo builder nếu chưa có: BuildKit chạy trong container nên cần cấu hình riêng
:: để push tới registry HTTP (insecure-registries của Docker Desktop không áp dụng)
docker buildx inspect %BUILDER% >nul 2>&1
if not errorlevel 1 goto :builder_ready

echo ===== Creating buildx builder %BUILDER% =====
set "BUILDKIT_CFG=%TEMP%\buildkitd-%BUILDER%.toml"
> "%BUILDKIT_CFG%" echo [registry."%REGISTRY%"]
>>"%BUILDKIT_CFG%" echo   http = true
>>"%BUILDKIT_CFG%" echo   insecure = true
docker buildx create --name %BUILDER% --driver docker-container --platform %PLATFORM% --buildkitd-config "%BUILDKIT_CFG%"
if errorlevel 1 (
  echo [ERROR] Could not create buildx builder %BUILDER%.
  goto :fail
)
echo.

:builder_ready
echo ===== Building and pushing image [%PLATFORM%] =====
docker buildx build ^
  --builder %BUILDER% ^
  --platform %PLATFORM% ^
  -f %DOCKERFILE% ^
  -t %IMAGE%:latest ^
  -t %IMAGE%:%VERSION% ^
  --provenance=false ^
  --push ^
  .
if errorlevel 1 (
  echo.
  echo [ERROR] Build or push failed!
  goto :fail
)

echo.
echo ===== Build and push completed successfully =====
echo   %IMAGE%:latest
echo   %IMAGE%:%VERSION%
echo.
echo Deploy on aaPanel with docker/docker-compose.aapanel.yml
echo.
pause
exit /b 0

:fail
echo.
pause
exit /b 1
