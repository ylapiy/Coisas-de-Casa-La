@echo off
title Contas de Casa

cd /d "%~dp0"
if not exist docker-compose.yml cd ..
if not exist docker-compose.yml (
  echo Nao achei o docker-compose.yml. Coloque este .bat na pasta do projeto.
  pause
  exit /b 1
)

docker info >nul 2>&1
if not errorlevel 1 goto docker_ok

echo Abrindo o Docker Desktop...
start "" "C:\Program Files\Docker\Docker\Docker Desktop.exe"

echo Esperando o Docker ficar pronto...
set /a tentativas=0
:espera_docker
timeout /t 3 /nobreak >nul
docker info >nul 2>&1
if not errorlevel 1 goto docker_ok
set /a tentativas+=1
if %tentativas% lss 60 goto espera_docker
echo.
echo O Docker nao ficou pronto em 3 minutos. Abra o Docker Desktop e tente de novo.
pause
exit /b 1

:docker_ok
echo Ligando o banco e a tela...
docker compose up -d
if errorlevel 1 (
  echo.
  echo Deu erro ao ligar o sistema. Veja a mensagem acima.
  pause
  exit /b 1
)

echo Esperando a tela responder...
set /a tentativas=0
:espera_web
curl -s -o nul http://localhost:8000
if not errorlevel 1 goto abrir
set /a tentativas+=1
if %tentativas% geq 60 (
  echo.
  echo A tela nao respondeu. Rode "docker compose logs web" para ver o erro.
  pause
  exit /b 1
)
timeout /t 2 /nobreak >nul
goto espera_web

:abrir
:: 5. Abre no navegador
start "" http://localhost:8000  





