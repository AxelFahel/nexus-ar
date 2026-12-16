# NEXUS AR

**Jogo original de laser tag em realidade aumentada (RA) para celulares Android na horizontal, sem óculos, usando a câmera traseira e a mesma rede Wi-Fi local — sem nuvem, sem cadastro online, sem anúncios e sem necessidade de internet durante a partida.**

---

## Visão Geral

- **Motor:** Godot Engine `4.7.2-stable` (GDScript tipado, renderizador `Mobile` / Vulkan, `ENetMultiplayerPeer`).
- **Arte 3D:** Blender `5.2.3 LTS` exportado em glTF/GLB PBR (6 blasters fictícios originais com tampa articulada `HatchPivot` e célula energética removível `EnergyCellPivot`, drone holográfico 3D e pedestal do arsenal).
- **Câmera e Identificação RA:** `NativeCameraPlugin` v3.0 (Android Camera2/CameraX com `auto_upright`) + detector `AprilTag tag36h11` embarcado com homografia projetiva e correção de erro Hamming + plugin nativo Kotlin `NexusAndroidBridge` (MulticastLock, IPv4 Wi-Fi e telemetria térmica/bateria).
- **Modos de Jogo (5):**
  1. **Todos contra todos (FFA)** — placar individual por meta ou tempo.
  2. **Equipes (2 ou 4 equipes)** — pontuação coletiva, retorno e fogo amigo configuráveis.
  3. **Último sobrevivente** — uma vida por participante; empate em eliminação simultânea.
  4. **Duelo (1×1)** — melhor de 3 ou 5 rodadas; rodada empatada é repetida.
  5. **Treinamento offline** — funciona sem Wi-Fi, segundo aparelho ou cartão, com drones 3D holográficos sobre a câmera ao vivo (com rastreamento 3DOF por giroscópio) ou arena virtual alternativa.

---

## Pré-requisitos e Versões Fixadas

| Ferramenta / Componente | Versão Efetiva | Finalidade |
|---|---|---|
| Godot Engine (Standard) | `4.7.2.stable.official.ed1daf0bf` | Editor, runtime, testes headless e exportação Android |
| Godot Export Templates | `4.7.2.stable` | Templates Android e base Gradle (`android_source.zip`) |
| Microsoft OpenJDK | `17.0.21.21-hotspot` | Compilação Gradle/Kotlin |
| Android SDK Platform / Build-Tools | `android-36` / `36.1.0` (`minSdk 24`) | Empacotamento e assinatura APK |
| `NativeCameraPlugin` (Android) | `v3.0` (MIT) | Captura contínua da câmera traseira no Android |
| `NexusAndroidBridge` (Kotlin) | `1.0.0` (fonte inclusa) | MulticastLock Wi-Fi, IPv4 LAN, bateria e estado térmico |
| Blender LTS | `5.2.3 LTS` | Modelagem PBR e exportação `.glb` + miniaturas |
| Python + Pillow + NumPy + FFmpeg | `3.11` / `13.0` / `2.4.6` / `9.0.2` | Geração reproduzível de marca, ícones, áudio e cartões |

---

## Estrutura do Projeto

```text
.
├── project.godot                     # Configuração do projeto Godot 4.7 (Mobile, Landscape)
├── export_presets.cfg                # Preset Android SEM segredos/senhas/chaves
├── default_bus_layout.tres           # Barramentos separados: Master, Music, SFX, Voice
├── assets/
│   ├── branding/                     # Marca vetorial SVG + PNGs + ícone adaptativo Android
│   ├── fonts/                        # Oxanium, Rajdhani, Barlow Condensed (OFL 1.1)
│   ├── icons/                        # 34 ícones vetoriais originais de interface e HUD
│   ├── avatars/                      # 8 avatares táticos originais com capacete
│   ├── models/                       # 6 blasters PBR .glb + drone + pedestal holográfico
│   ├── textures/                     # Miniaturas dos blasters + terraço Fortaleza + arena treino
│   └── audio/                        # 33 SFX originais + trilha ambiente + 10 locuções PT-BR
├── scenes/                           # Abertura, perfil, menu, sala, lobby, arsenal, partida, treino, resultados, histórico, config, cartões
├── ui/hud/                           # MatchHUD multitoque, ArOverlayCanvas, Editor de HUD, seletor radial
├── scripts/
│   ├── core/                         # AppState (roteamento, botão Voltar, áreas seguras, telemetria)
│   ├── storage/                      # StorageService (JSON versionado, escrita atômica + .bak)
│   ├── camera/                       # CameraService (fonte única, transform compartilhado, pausa/retomada)
│   ├── markers/                      # AprilTag36h11 (gerador + detector CV) e MarkerTracker
│   ├── network/                      # NetworkService (ENet), LanDiscovery (UDP), QrCodeGenerator (offline)
│   ├── gameplay/                     # MatchManager (autoridade no anfitrião) e WeaponController (3D)
│   ├── audio/                        # AudioService (pool SFX, música, locuções com legenda visual)
│   ├── resources/                    # Classes tipadas BlasterResource, MatchRules, Scoring, GraphicsProfile
│   └── ui/                           # NexusTheme (paleta oficial, daltonismo, modais de segurança)
├── resources/                        # .tres editáveis dos 6 blasters, regras, pontuação e perfis gráficos
├── effects/shaders/                  # Vinheta coral de dano + estilhaços, dessaturação de eliminação, disco holográfico
├── addons/                           # NativeCameraPlugin v3.0 + GMPShared + licença
├── android_plugins/                  # Código-fonte Kotlin + Gradle do NexusAndroidBridge
├── tests/                            # Suite automatizada unitária/lógica + teste E2E ENet em 2 processos
├── printables/                       # 16 cartões AprilTag tag36h11 individuais + folhas A4 + PDF + HTML
├── tools/                            # Scripts reproduzíveis de arte, áudio e build do APK
├── docs/                             # Arquitetura, protocolo, manual de 2 celulares, relatório e capturas reais
├── builds/                           # Saída do APK de desenvolvimento (nexus-ar-dev.apk)
└── THIRD_PARTY_NOTICES.md            # Licenças, origens e atribuições de todos os componentes
```

---

## Como Abrir e Importar no Godot 4

1. Instale o **Godot 4.7.2-stable** (versão padrão, não Mono/C#).
2. Abra o Gerenciador de Projetos do Godot, clique em **Importar** e selecione `project.godot`.
3. Aguarde a importação automática dos modelos `.glb`, fontes, texturas e áudios.
4. Pressione **F5** para executar no desktop (para testes de menus, arsenal, treino, cartões e rede local).

---

## Como Compilar e Instalar o APK Android

### Build reproduzível por linha de comando (Windows PowerShell)

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File ".\tools\build_android_apk.ps1"
```

O script:
- Configura caminhos locais do SDK Android (`android-36`, `build-tools;36.1.0`), JDK 17 e `debug.keystore` **apenas** nas configurações locais do editor (`%APPDATA%\Godot\editor_settings-4.7.tres`), mantendo `export_presets.cfg` 100% livre de segredos.
- Prepara o projeto Gradle oficial do Godot 4.7.2, integra o fonte Kotlin `NexusAndroidBridge.kt` e inclui o `NativeCameraPlugin` v3.0.
- Gera `builds/nexus-ar-dev.apk`.

### Instalação em celulares Android via ADB

```powershell
adb install -r ".\builds\nexus-ar-dev.apk"
```

Ou copie `builds/nexus-ar-dev.apk` para o celular e abra o arquivo permitindo "Instalar apps desconhecidos" para o gerenciador de arquivos.

---

## Permissões Android e Privacidade

O aplicativo solicita apenas permissões estritamente necessárias à função acionada:

| Permissão | Motivo de uso |
|---|---|
| `CAMERA` | Captura ao vivo da câmera traseira para visualização RA e leitura local dos cartões AprilTag. |
| `INTERNET`, `ACCESS_WIFI_STATE`, `ACCESS_NETWORK_STATE` | Comunicação direta ENet na rede Wi-Fi local (não acessa internet nem servidores externos). |
| `CHANGE_WIFI_MULTICAST_STATE` | Permite `MulticastLock` para descoberta automática de salas na rede Wi-Fi local. |
| `VIBRATE` | Retorno tátil opcional em disparo, recarga, dano e eliminação. |

**Garantia de privacidade:** todo processamento de imagem ocorre exclusivamente na memória RAM do aparelho. Nenhuma foto, vídeo, biometria, dado pessoal ou senha é gravado, enviado pela rede ou registrado em logs. Em **Configurações**, é possível excluir todos os dados locais com confirmação.

---

## Controles e Experiência de Jogo

- **Disparo (botão laranja):** toque único ou contínuo conforme o blaster (`PULSE`, `VOLT`, `TITAN` contínuos; `NOVA`, `ORBIT`, `SPECTRA` toque único). Interrompido automaticamente ao soltar, perder foco, pausar ou ser eliminado.
- **Recarga (botão ciano):** abre a tampa superior do blaster, ejeta/dissolve a célula virtual e encaixa uma nova célula sincronizada com o anel `RECARREGANDO`.
- **Troca de Equipamento:** toque breve no indicador de cargas (ou no botão de troca) alterna entre Espaço 1 e Espaço 2; **pressão longa** no indicador abre o **seletor radial** com prévia de cargas e cancelamento no centro.
- **Editor de HUD:** acessível pelo menu de pausa da partida/treino — arraste controles, ajuste escala/opacidade, ative **Modo Canhoto** e restaure padrões.
- **Botão Voltar (Android):** pede confirmação antes de sair da partida e salva/protege alterações em telas de perfil e configurações.

---

## Solução de Falhas Comuns

- **Sala não aparece automaticamente na busca Wi-Fi:** verifique se ambos os celulares estão no mesmo Wi-Fi (sem isolamento de clientes/AP Isolation ativado no roteador) ou use **Convite QR** / **IP e porta manual** exibidos no Lobby do anfitrião.
- **Câmera não abre:** confira a permissão da câmera nas Configurações do Android; o app exibe diagnóstico claro e botão para solicitar novamente.
- **Cartão não é lido:** imprima o PDF `printables/NEXUS-AR-Cartoes-AprilTag-A4.pdf` em papel fosco (evitando brilho especular), mantenha a borda branca intacta (zona de silêncio) e boa iluminação. Sem impressora, use um segundo dispositivo no menu **Cartões → Exibir em Tela Cheia (2º Visor de Teste)**.

---

## Documentação Complementar

- [Arquitetura e Protocolo de Rede](docs/ARQUITETURA_E_PROTOCOLO.md)
- [Manual para Jogar em Dois Celulares e Cartões AprilTag](docs/MANUAL_DOIS_CELULARES_E_CARTOES.md)
- [Relatório de Testes, Build e Verificação Visual](docs/RELATORIO_TESTES_E_BUILD.md)
- [Avisos e Licenças de Terceiros](THIRD_PARTY_NOTICES.md)
