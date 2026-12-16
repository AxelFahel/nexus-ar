# Relatório de Testes, Build e Verificação — NEXUS AR

Data da verificação: `2026-12-16`  
Ambiente de build e testes: Windows 11 (x64), GPU NVIDIA GeForce RTX 5050 Laptop (Vulkan 1.4.351 — Forward Mobile), Godot `4.7.2-stable (ed1daf0bf)`, Blender `5.2.3 LTS`, Microsoft OpenJDK `17.0.21.21-hotspot`, Android SDK `android-36` + Build-Tools `36.1.0`.  
Celulares Android conectados via ADB neste ambiente: **0** (`adb devices` vazio).

---

## 1. Status Consolidado (Implementado × Testado × Não Testado × Bloqueado)

| Área / Módulo | Status | Evidência / Observação Honesta |
|---|---|---|
| Identidade visual, marca SVG/PNG, 34 ícones, 8 avatares, fontes OFL | **Implementado e Testado** | `svg_audit.py` = 99/100; 100% acentuação PT-BR verificada em todas as fontes; verificado nas 10 capturas reais. |
| 6 Blasters 3D PBR `.glb` + Drone + Pedestal + Miniaturas (Blender 5.2.3) | **Implementado e Testado** | Todos os 8 `.glb` importados no Godot 4.7.2 sem erros; `HatchPivot`, `EnergyCellPivot` e `MuzzlePoint` verificados em execução real. |
| Áudio original (33 SFX + música ambiente + 10 locuções PT-BR) | **Implementado e Testado** | WAV 44.1 kHz gerados e mapeados em `AudioService` nos barramentos `Master/Music/SFX/Voice` com legendas visuais equivalentes. |
| Persistência JSON versionada, escrita atômica, `.bak` e limpeza local | **Implementado e Testado** | 10/10 asserções aprovadas em `tests/run_all_tests.gd` (incluindo corrupção proposital e recuperação via `.bak`). |
| Convite QR offline (ISO/IEC 18004) sem senha | **Implementado e Testado** | 5/5 asserções aprovadas (`QrCodeGenerator`, parsing válido/inválido, garantia de ausência de senha). |
| Detector AprilTag `tag36h11` + `MarkerTracker` + 16 Cartões Imprimíveis | **Implementado e Testado (Simulado/Sintético)** | 9/9 asserções aprovadas (IDs 0, 1, 5, 11 e rotação 90° ID 3; rejeição de próprio ID, desconhecido, duplicado e alvo perdido > 0,35 s). |
| Alinhamento Câmera/Sobreposição (`16:9`, `18:9`, `19,5:9`, `20:9`, `4:3`) | **Implementado e Testado** | 5/5 asserções matemáticas de inversão exata (`erro < 0.001`) em `CameraService.compute_cover_transform()`. |
| Regras de Combate, 6 Blasters, Recarga, Troca, Escudo, Assistências, 5 Modos, Empate, MVP | **Implementado e Testado** | 19/19 asserções aprovadas, incluindo exatamente a regra PULSE (`100→75`, `+10`, deduplicação de `event_id`, 4 acertos = `140` pts pré-bônus + 1 eliminação + retorno 3 s + proteção 2 s). |
| Rede LAN ENet (2 processos reais: Host + Cliente) | **Implementado e Testado (Simulação em 2 Processos Locais)** | `run_lan_e2e_dual_process.gd` executado em 2 instâncias Godot independentes sobre `127.0.0.1:45957`: rejeição de senha errada, handshake, vínculo de cartões distintos, `100→75`, replay bloqueado, eliminação `140` pts, retorno `100 PV`, recarga e troca — ZERO erros/avisos ENet. |
| 13 Cenas interativas, HUD multitoque, Editor de HUD, Seletor Radial, Shaders | **Implementado e Verificado Visualmente** | Todas as 13 `.tscn` compilam e instanciam sem erro; 10 capturas reais em GPU Vulkan (`1280×720`) comparadas lado a lado com as 8 telas de referência. |
| Build do APK Android (`NativeCameraPlugin v3.0` + `NexusAndroidBridge`) | **Compilado e Assinado** | `builds/nexus-ar-dev.apk` (`84.58 MB`), assinatura v2 verificada via `apksigner`, ambos os plugins v2 presentes no manifesto (`aapt2`). |
| Câmera traseira física, giroscópio físico, leitura óptica de papel impresso e medição de FPS/aquecimento/bateria em 2 celulares reais | **Não Testado em Hardware Físico** | Nenhum celular Android conectado via ADB neste ambiente. **Não declaramos FPS, temperatura ou validação óptica física sem medições em aparelhos reais.** |
| Bloqueios técnicos | **Nenhum bloqueio de compilação** | Todas as ferramentas necessárias estavam disponíveis ou foram configuradas localmente. |

---

## 2. Registro de Execução das Suítes Automatizadas

### Suíte 1 — Unitária, Visão Computacional, Persistência e Regras (`tests/run_all_tests.gd`)
- **Comando:** `Godot_v4.7.2-stable_win64_console.exe --headless --path "." -s res://tests/run_all_tests.gd`
- **Resultado obtido:** **`84 PASSOU | 0 FALHOU`** (exit code `0`, zero `SCRIPT ERROR`).
- **Cenários cobertos:**
  - 6 blasters `.tres`/`.glb`/miniaturas, 4 perfis gráficos `.tres`, instanciação das 13 cenas `.tscn`.
  - Escrita atômica JSON, geração de `.bak`, recuperação após corrupção proposital, deduplicação por `match_id`, isolamento de estatísticas de Treino vs Multijogador e `erase_all_local_data()`.
  - Geração e validação de QR offline sem senha.
  - Decodificação real de AprilTag `tag36h11` em imagens sintéticas (0° e 90°), rejeição de próprio ID, ID desconhecido, duplicado no mesmo quadro e expiração de alvo perdido.
  - Alinhamento câmera/sobreposição em `1280×720`, `1440×720`, `1560×720`, `1600×720` e `1024×768`.
  - Fogo amigo desativado, critério de aceitação PULSE (`100→75`, `+10`, deduplicação de `event_id`, 4 acertos = `140` pts + 1 eliminação), retorno em 3 s com restauração a `100 PV` e proteção de 2 s, quebra de proteção no primeiro disparo ofensivo, acerto no núcleo (`+20` exclusivos sem multiplicar dano), assistência em janela de 10 s (`+50`), recarga parcial/cheia/reserva limitada, troca preservando saldo, Duelo Md3 com repetição de rodada empatada, Último Sobrevivente e cálculo de MVP pré-bônus (`+250`).

### Suíte 2 — Integração LAN ENet em Dois Processos Reais (`tests/integration/run_lan_e2e_dual_process.gd`)
- **Tipo:** Simulação em processos independentes locais (substituindo temporariamente dois celulares físicos).
- **Resultado obtido:** **APROVADO** (zero erros/warnings no Host e Cliente; pacotes delta incrementais abaixo do MTU ENet 1392 B).
- **Evidência registrada:**
  - `[CLIENT PASS] Senha incorreta rejeitada corretamente`
  - `[CLIENT PASS] Conectado ao anfitriao via ENet LAN!`
  - `[CLIENT] Apos Hit 1: Host HP=75, Client Pts=10`
  - `[CLIENT PASS] Replay duplicado ignorado pelo host (HP mantido em 75)!`
  - `[CLIENT PASS] 140 pontos confirmados apos 4 acertos PULSE + 1 eliminacao!`
  - `[CLIENT] Host retornou a arena com HP=100`
  - `[CLIENT PASS] E2E LAN Completo (ENet + Auth + 100->75 + Dedupe + 140pts Elim + Respawn + Reload + Swap)!`

---

## 3. Registro de Compilação do APK de Desenvolvimento

- **Comando reproduzível:** `powershell -NoProfile -ExecutionPolicy Bypass -File ".\tools\build_android_apk.ps1"`
- **Saída:** `builds/nexus-ar-dev.apk`
- **Tamanho:** `84,58 MB`
- **SHA-256:** `A2E73FD00B2572B9D8E425082F707D2E00F2A9AA12A9C5BF96AB62B38B134524`
- **Verificação `apksigner`:** `Verifies` (APK Signature Scheme v2 = `true`, 1 assinante debug local).
- **Verificação `aapt2`:**
  - `package`: `com.nexusar.lasertag` (`versionCode=1`, `versionName=1.0.0-dev`)
  - `minSdkVersion`: `24` | `targetSdkVersion`: `36` | `ABI`: `arm64-v8a`
  - Plugins Android v2 embarcados: `org.godotengine.plugin.v2.NativeCameraPlugin` e `org.godotengine.plugin.v2.NexusAndroidBridge`
  - Permissões: `CAMERA`, `INTERNET`, `ACCESS_WIFI_STATE`, `ACCESS_NETWORK_STATE`, `CHANGE_WIFI_MULTICAST_STATE`, `VIBRATE`.

---

## 4. Capturas Reais da Aplicação Executada (Separadas das Artes Conceituais)

Todas as imagens em `docs/screenshots/` são **capturas reais renderizadas pelo Godot 4.7.2 em Vulkan (`1280×720`)** — distintas das pranchas conceituais em `NEXUS-AR-Imagens/`:

- `docs/screenshots/01_menu_principal.png` — Menu Principal (terraço Fortaleza + PULSE 3D interativo + Wi-Fi real)
- `docs/screenshots/02_lobby_equipes.png` — Lobby (`SALA 4821`, Equipe Azul / Laranja, avatares, TAGs, Prontidão, Iniciar)
- `docs/screenshots/03_arsenal.png` — Arsenal (pedestal holográfico 3D + barras segmentadas + carrossel dos 6 blasters)
- `docs/screenshots/04_configurar_partida.png` — Configurar Partida (modos, equipes, duração, PV, toggles e Criar Sala)
- `docs/screenshots/05_partida_treino_normal.png` — HUD de Partida/Treino ativo (mira, drones holográficos, PV, munição, botões multitoque)
- `docs/screenshots/06_partida_recarga.png` — Estado de Recarga (anel circular `RECARREGANDO 0,7 s` + legenda de locução)
- `docs/screenshots/07_partida_dano.png` — Dano Virtual (`« −25 PV »`, vinheta coral com estilhaços nas bordas, barra crítica em vermelho)
- `docs/screenshots/08_partida_eliminado.png` — Eliminação e Retorno (fundo dessaturado, emblema coral quebrado, `ELIMINADO`, `Retorno em 3 s`, `VER PLACAR`)
- `docs/screenshots/09_resultado_vitoria.png` — Tela de Vitória com MVP pré-bônus e ranking detalhado
- `docs/screenshots/10_cartoes_apriltag.png` — Estúdio de Cartões AprilTag `tag36h11` e teste de decodificação

---

## 5. Checklist Pendente Exclusivamente em Dois Celulares Físicos

Quando dois aparelhos Android estiverem disponíveis na mesma rede Wi-Fi, executar o roteiro de `docs/MANUAL_DOIS_CELULARES_E_CARTOES.md`:
1. Confirmar abertura e `auto_upright` da câmera traseira física via `NativeCameraPlugin` após conceder, recusar e revogar permissão.
2. Confirmar suspensão/retomada do app Android durante a partida (liberação e recuperação da câmera).
3. Validar distância máxima/mínima e iluminação real (interna/externa) na leitura dos cartões AprilTag `tag36h11` impressos em papel fosco.
4. Medir FPS, tempo de quadro, frequência real da análise visual (Hz), consumo de bateria e estado térmico via `Settings → Telemetria Real`.
5. Executar a partida completa A×B com `PULSE` (`100→75→0`, `140 pts`, retorno, recarga, troca, reconexão Wi-Fi e revanche).
