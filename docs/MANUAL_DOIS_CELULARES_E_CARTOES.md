# Manual Prático: Cartões AprilTag e Partida em Dois Celulares

## 1. Preparação dos Cartões de Identificação (`tag36h11`)

Os cartões de identificação estão prontos para impressão na pasta `printables/`:

- **PDF consolidado A4 (recomendado):** `printables/NEXUS-AR-Cartoes-AprilTag-A4.pdf` (4 páginas A4, 16 cartões numerados `TAG #01` a `TAG #16`).
- **Impressão pelo navegador:** abra `printables/imprimir_cartoes.html` e clique em **Imprimir Cartões**.
- **PNGs individuais (300 DPI):** `printables/card_01_tag36h11_id0.png` até `card_16_tag36h11_id15.png`.
- **Exportação dentro do app:** acesse **Menu Principal → Cartões → Exportar PNG Imprimível Local**.

### Boas práticas de impressão e uso
1. Imprima em **escala 100%** (sem reduzir margens) em **papel fosco** (evita reflexos fortes de sol ou lâmpadas).
2. Recorte respeitando a borda cinza externa — **nunca dobre ou cubra a borda branca** ao redor do quadrado preto do AprilTag.
3. Fixe o cartão no peito (colete, crachá ou suporte rígido) em posição visível para a câmera traseira dos outros jogadores.
4. **Sem impressora (teste rápido):** abra **Cartões → Exibir em Tela Cheia (2º Visor de Teste)** em um notebook, tablet ou terceiro celular para apontar a câmera de jogo. **Nunca dependa de exibir o próprio cartão na mesma tela usada para jogar**, pois a câmera traseira permanece voltada ao ambiente durante toda a partida.

---

## 2. Como Jogar em Dois Celulares (Wi-Fi Local sem Internet)

1. **Instale o mesmo APK** (`builds/nexus-ar-dev.apk`) nos celulares **A** e **B**.
2. **Conecte ambos na mesma rede Wi-Fi** (ou ative o Roteador Wi-Fi/Hotspot local no celular A e conecte o celular B — não precisa de plano de dados ou internet).
3. **Crie perfis distintos** ao abrir o app pela primeira vez (ex.: `AXEL` no celular A e `MAX` no celular B).
4. **Celular A (Anfitrião):**
   - Toque em **Criar Sala**.
   - Escolha **Equipes (2 equipes)**, **5 MIN**, **100 PV**, retorno **3 s**, proteção **2,0 s**, dano entre aliados **desativado** (ou ajuste como preferir).
   - Toque em **Criar Sala** → o celular A entra no Lobby (`SALA XXXX`) e hospeda + joga.
5. **Celular B (Participante):**
   - Toque em **Entrar na Sala**.
   - Selecione a sala descoberta automaticamente no Wi-Fi (ou digite o **código de 4 dígitos**, use o **Convite QR** exibido no Lobby do celular A ou informe o **IP e porta** manualmente).
6. **Vínculo de Cartões e Equipamento no Lobby:**
   - No celular A, toque em **Cartão AprilTag** e vincule `TAG #01` (usado fisicamente pelo jogador A).
   - No celular B, toque em **Cartão AprilTag** e vincule `TAG #02` (usado fisicamente pelo jogador B).
   - Escolha equipes opostas (**Equipe Azul** e **Equipe Laranja**) e, se desejar, personalize seu blaster em **Arsenal** (ex.: `PULSE` no Espaço 1 e `ORBIT` no Espaço 2).
   - Ambos tocam em **✓ Marcar Pronto**.
7. **Início e Câmera RA:**
   - O anfitrião (celular A) toca em **▶ INICIAR**, confirma o aviso de segurança do ambiente e inicia a contagem sincronizada `5, 4, 3, 2, 1`.
   - Ao abrir a partida, conceda a permissão da câmera traseira nos dois celulares.
   - O HUD exibe `"RA ATIVA • PROCURANDO NA CÂMERA: MAX (#02)"`. Ao enquadrar o cartão `TAG #02` do oponente, o disco holográfico trava automaticamente sobre o alvo com distância estimada e nome/vida!

---

## 3. Roteiro de Aceitação em Dois Celulares (Verificação Completa)

Com `100 PV`, sem escudo, proteção expirada e `PULSE` (25 de dano virtual):
1. **Acerto 1 (comum no disco externo):** a vida de B cai de `100` para `75 PV` nos dois aparelhos; A ganha `+10` pontos e recebe confirmação visual em X + som. B vê `« −25 PV »`, vinheta coral nas bordas e redução animada da barra.
2. **Acertos 2, 3 e 4:** no 4º acerto válido, a vida de B zera (`0 PV`) → **uma única eliminação** é confirmada (`140` pontos para A antes de bônus de vitória: `4×10 + 100`).
3. **Eliminação e Retorno:** B vê a tela dessaturada **ELIMINADO** com emblema coral quebrado, responsável (`AXEL`), `Retorno em 3 s` e botão **Ver Placar**. Após 3 s, a vida volta a `100 PV` com aviso `"De volta à arena"` e proteção de 2 s (encerrada no primeiro disparo de B).
4. **Recarga e Troca:** dispare algumas cargas e toque no botão ciano de recarga para ver a tampa abrir, a célula se dissolver e o anel `RECARREGANDO` acompanhar o tempo real. Toque rapidamente no indicador de munição para alternar para `ORBIT` (ou pressione e segure para abrir o seletor radial).
5. **Encerramento, Histórico e Revanche:** ao terminar o tempo/meta, confira as telas de **VITÓRIA / DERROTA / EMPATE**, MVP, gravação única em **Histórico** e revanche via **Jogar novamente**.
6. **Treinamento Offline:** desligue o Wi-Fi, entre em **Treinamento** e pratique contra drones 3D holográficos sem segundo aparelho nem cartão.
