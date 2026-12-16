# Arquitetura Técnica e Protocolo LAN — NEXUS AR

## 1. Arquitetura Modular

O projeto segue separação estrita por responsabilidades (evitando scripts monolíticos globais):

```mermaid
flowchart TD
    UI[Cenas & HUD<br/>scenes/ + ui/hud/] --> App[AppState<br/>Roteamento, Back, SafeArea, Telemetria]
    UI --> Storage[StorageService<br/>JSON Versionado + Atômico + .bak]
    UI --> Audio[AudioService<br/>Master/Music/SFX/Voice + Legendas]
    UI --> Cam[CameraService<br/>NativeCamera v3.0 + Cover Transform]
    Cam --> CV[AprilTag36h11 + MarkerTracker<br/>Thread Assíncrona, Último Quadro]
    UI --> Net[NetworkService + LanDiscovery + QrCodeGenerator<br/>ENet LAN + UDP Beacon + QR Offline]
    Net --> Match[MatchManager<br/>Autoridade Única no Anfitrião]
    Match --> Res[Resources .tres<br/>6 Blasters, Regras, Pontuação, Perfis Gráficos]
    UI --> Wep[WeaponController 3D<br/>GLB PBR + HatchPivot + EnergyCellPivot]
```

### Máquina de Estados de Navegação
`SPLASH` (<= 3 s, pulável) → `PROFILE` (1º acesso) → `MENU` ↔ (`CREATE_ROOM` / `FIND_ROOM` / `ARSENAL` / `HISTORY` / `CARDS` / `SETTINGS` / `TRAINING`) → `LOBBY` → `COUNTDOWN (5 s sincronizados)` → `MATCH` (`ATIVO` ↔ `ELIMINADO/RETORNO` / `PAUSA GLOBAL`) → `RESULTS` (`VITÓRIA` / `DERROTA` / `EMPATE`) → `LOBBY` ou `MENU`.

---

## 2. Protocolo de Rede LAN Autoritativo (ENetMultiplayerPeer)

- **Transporte:** `ENetMultiplayerPeer` (porta padrão `45900`, fallback automático `45901..45909`).
- **Descoberta LAN:** `PacketPeerUDP` na porta `45910` (broadcast + sub-rede local + sonda ativa `NEXUS_PROBE` / `NEXUS_BEACON` com medição de RTT real). No Android, `NexusAndroidBridge.setMulticastLock(true)` habilita recepção de pacotes broadcast/multicast.
- **Convite QR Offline:** formato `NEXUSAR|v1|<codigo_4d>|<ip>|<porta>|<tem_senha_0_1>`, codificado offline em ISO/IEC 18004 (ECC-M) por `QrCodeGenerator`. **A senha nunca é incluída no QR nem gravada em logs.**

### Mensagens RPC Principais

| Canal | Direção | Modo ENet | Payload / Responsabilidade |
|---|---|---|---|
| `_c2s_join_handshake` | Cliente → Host | `reliable` | `protocol_version`, senha (em trânsito LAN), perfil do jogador |
| `_s2c_join_accepted` / `_rejected` | Host → Cliente | `reliable` | Snapshot da sala ou erro explícito (`wrong_password`, `room_full`, `version_mismatch`, `duplicate_player`, `match_in_progress`) |
| `_s2c_lobby_state` | Host → Todos | `reliable` | Lista de participantes, equipes, prontidão, cartões vinculados, regras |
| `_s2c_countdown_state` | Host → Todos | `reliable` | Contagem sincronizada de 5 s ou motivo de cancelamento |
| `_s2c_match_start` | Host → Todos | `reliable` | Cópia completa (`build_full_snapshot`) para início e reconexão |
| `_s2c_state_snapshot` | Host → Todos | `unreliable_ordered` | Delta incremental compacto (`build_incremental_delta`, < 500 bytes, abaixo do MTU 1392 B) a ~6,6 Hz |
| `_c2s_fire_event` | Cliente → Host | `reliable` | `session_id`, `round_index`, `seq`, `event_id` único, `target_peer_id`, `target_tag_id`, `hit_zone`, `confidence` |
| `_s2c_hit_confirmed` / `_damage_received` | Host → Todos | `reliable` | Confirmação oficial de acerto, dano efetivo, absorção de escudo e pontuação |
| `_s2c_player_eliminated` / `_respawned` | Host → Todos | `reliable` | Eliminação única, assistências (janela 10 s), retorno sincronizado e proteção |
| `_c2s_reload_start` / `_c2s_swap_weapon` | Cliente → Host | `reliable` | Solicitações validadas de recarga e troca de equipamento |
| `_s2c_match_finished` | Host → Todos | `reliable` | Resultado único, vencedor, MVP pré-bônus, bônus pós-vitória e ranking final |
| `_c2s_ping` / `_s2c_pong` | Bidirecional | `unreliable` | Medição contínua de RTT e detecção de perda de conexão (> 4 s) |

### Validação no Anfitrião e Limite de Confiança Documentado (Seção 16)
O anfitrião valida todas as regras determinísticas: autenticidade do remetente, sessão e rodada ativas, **deduplicação rigorosa por `event_id`**, jogador vivo/conectado, estado de recarga, saldo de cargas, cadência mínima por `BlasterResource`, vínculo válido entre `target_peer_id` e `target_tag_id`, proteção pós-retorno e regras de fogo amigo.

**Limite técnico documentado:** embora o anfitrião valide todas as regras de sessão, cadência, munição, estado e deduplicação, **uma observação visual enviada pelo cliente (`hit_zone`, `target_tag_id`) não prova criptograficamente o que a câmera física do cliente enxergou naquele instante** (pois imagens de vídeo não são transmitidas pela rede por privacidade e largura de banda). O protocolo pressupõe partidas presenciais amistosas em LAN.

### Reconexão e Perda do Anfitrião
- Se um cliente cair durante a partida, o anfitrião reserva sua vaga pelo `player_id` durante `reconnect_window_sec` (padrão 45 s). Ao reconectar, o jogador recebe `_s2c_match_start` com o snapshot completo e retoma sua pontuação/vida/cartão sem duplicação.
- Se o anfitrião encerrar ou ficar inacessível, os clientes recebem `session_closed("host_lost")`, encerram a sessão de forma consistente e retornam ao menu **sem declarar vitória por falha de rede**.

---

## 3. Câmera e Visão Computacional (AprilTag `tag36h11`)

1. **Fonte única:** `CameraService` usa `NativeCameraPlugin` v3.0 no Android (selecionando a câmera traseira `not is_front_facing()`, `auto_upright = true`), libera a câmera ao sair de cena e recupera automaticamente após suspensão (`NOTIFICATION_APPLICATION_PAUSED` / `RESUMED`).
2. **Alinhamento unificado:** `CameraService.compute_cover_transform(viewport_size)` calcula um único `Rect2` de recorte proporcional (`16:9`, `18:9`, `19,5:9`, `20:9` e tablets). Tanto o `TextureRect` do vídeo quanto `ArOverlayCanvas` e o teste de mira central usam `map_frame_norm_to_screen()` / `map_screen_to_frame_norm()`.
3. **Pipeline AprilTag `tag36h11` assíncrono:**
   - Executa em `Thread` dedicada com taxa configurável (`10–20 Hz` conforme perfil gráfico), analisando sempre **somente o quadro mais recente** (nunca enfileira quadros atrasados).
   - Etapas: escala para largura configurada (`180–320 px`) → luminância → limiarização adaptativa via imagem integral 2D → componentes conectados → candidatos de quadrilátero convexo → homografia projetiva 2D → verificação da borda preta 8×8 e zona branca externa → extração dos 36 bits oficiais `tag36h11` → correspondência nas 4 rotações (`0°/90°/180°/270°`) com distância Hamming ≤ 2 e margem ≥ 4.
   - `MarkerTracker` descarta o próprio cartão, cartões desconhecidos, duplicados/ambíguos no mesmo quadro, baixa confiança (< 0,55), sessão expirada e alvos ausentes há > 0,35 s.

---

## 4. Persistência Local Versionada

- Arquivos em `user://`: `nexus_profile.json`, `nexus_settings.json`, `nexus_history.json`, `nexus_hud_layout.json` (`schema_version = 1`).
- **Escrita atômica segura:** grava em `.tmp`, preserva cópia válida anterior em `.bak` e renomeia para o destino final.
- **Recuperação automática:** se o arquivo principal estiver corrompido, o sistema recupera automaticamente do `.bak` ou restaura padrões limpos sem travar o app.
- **Histórico deduplicado:** cada partida é gravada uma única vez pelo `match_id`, mantendo estatísticas de Treinamento isoladas do Multijogador.
