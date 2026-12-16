# THIRD-PARTY NOTICES — NEXUS AR

Este documento lista todos os componentes, plugins, bibliotecas, fontes e códigos de terceiros incorporados ao projeto **NEXUS AR**, incluindo origem, versão fixada, licença, modificações e atribuições. Todos os demais códigos GDScript/Kotlin, modelos 3D PBR, ícones, avatares, shaders, efeitos sonoros, trilha ambiente e cenários são originais do projeto NEXUS AR.

---

## 1. Motor e Exportação

### Godot Engine
- **Origem:** https://github.com/godotengine/godot
- **Versão fixada:** `4.7.2-stable` (`ed1daf0bf`)
- **Licença:** MIT License
- **Uso:** Motor de jogo, runtime Android, ENet integrado (`ENetMultiplayerPeer`) e template Gradle oficial.
- **Atribuição:** Copyright (c) 2014-present Godot Engine contributors; Copyright (c) 2007-2014 Juan Linietsky, Ariel Manzur.

---

## 2. Plugin de Câmera Android

### Godot Native Camera Plugin (`NativeCameraPlugin` + `GMPShared`)
- **Origem:** https://github.com/godot-mobile-plugins/godot-native-camera
- **Versão fixada:** `v3.0` (`NativeCameraPlugin-Android-v3.0.zip`)
- **Licença:** MIT License (cópia integral em `addons/NativeCameraPlugin/LICENSE.txt`)
- **Modificações:** Nenhuma modificação no binário AAR ou scripts GDScript do plugin; integrado via `CameraService` (`scripts/camera/camera_service.gd`).
- **Dependência declarada pelo plugin:** `androidx.appcompat:appcompat:1.7.1` (Apache-2.0, resolvida via Gradle).
- **Atribuição:** Copyright (c) 2026-present Cengiz (`cengiz-pz`).

---

## 3. Família de Marcadores Fiduciais

### AprilTag (`tag36h11` codewords & bit coordinate layout)
- **Origem:** https://github.com/AprilRobotics/apriltag (`tag36h11.c`)
- **Versão fixada:** `v3.4.5`
- **Licença:** BSD 2-Clause License
- **Uso:** Incorporação dos 24 primeiros códigos oficiais `tag36h11` e da tabela de coordenadas de bits (`BIT_X`, `BIT_Y`) em `scripts/markers/apriltag_36h11.gd` e `tools/generate_brand_and_icons.py` para geração de cartões imprimíveis e decodificação compatível com o padrão AprilTag `tag36h11`.
- **Atribuição:**
  > Copyright (C) 2013-2016, The Regents of The University of Michigan. All rights reserved.
  > Developed in the APRIL Robotics Lab under the direction of Edwin Olson (ebolson@umich.edu).
  > Redistribution and use in source and binary forms, with or without modification, are permitted under the BSD 2-Clause License.

---

## 4. Tipografia (Empacotada para Uso 100% Offline)

Todas as fontes abaixo foram obtidas diretamente do repositório oficial Google Fonts (https://github.com/google/fonts) e possuem suporte completo à acentuação em português brasileiro (`ÁÉÍÓÚÂÊÔÃÕÇ`):

### Oxanium
- **Origem:** https://github.com/google/fonts/tree/main/ofl/oxanium
- **Arquivo:** `assets/fonts/Oxanium-Variable.ttf`
- **Licença:** SIL Open Font License 1.1 (`assets/fonts/Oxanium-OFL.txt`)
- **Modificações:** Nenhuma; peso `wght=800` e inclinação óptica aplicados via `FontVariation` no Godot.

### Rajdhani
- **Origem:** https://github.com/google/fonts/tree/main/ofl/rajdhani
- **Arquivos:** `assets/fonts/Rajdhani-{Regular,Medium,SemiBold,Bold}.ttf`
- **Licença:** SIL Open Font License 1.1 (`assets/fonts/Rajdhani-OFL.txt`)
- **Modificações:** Nenhuma.

### Barlow Condensed
- **Origem:** https://github.com/google/fonts/tree/main/ofl/barlowcondensed
- **Arquivos:** `assets/fonts/BarlowCondensed-{Regular,Medium,SemiBold,Bold}.ttf`
- **Licença:** SIL Open Font License 1.1 (`assets/fonts/BarlowCondensed-OFL.txt`)
- **Modificações:** Nenhuma.

---

## 5. Ativos Originais do Projeto NEXUS AR

- **Marca e ícones (`assets/branding/`, `assets/icons/`, `assets/avatars/`):** criados proceduralmente em SVG/PNG por `tools/generate_brand_and_icons.py` (sem uso de materiais protegidos de jogos comerciais).
- **Modelos 3D PBR (`assets/models/*.glb`) e miniaturas (`assets/textures/thumb_*.png`):** modelados proceduralmente no Blender `5.2.3 LTS` via `tools/generate_blasters_blender.py`.
- **Cenários ilustrativos (`bg_fortaleza_terrace.png`, `bg_training_arena.png`):** artes ambientais originais sem marcas/personagens de terceiros, restritas aos menus e ao fallback virtual do treinamento.
- **Áudio (`assets/audio/sfx/`, `assets/audio/music/`, `assets/audio/voice/`):** efeitos sonoros e trilha ambiente sintetizados proceduralmente em Python/NumPy (`tools/generate_audio.py`) e locuções PT-BR locais processadas offline.
- **Plugin nativo Android (`android_plugins/nexus_android_bridge/`):** código Kotlin original criado para o NEXUS AR.
