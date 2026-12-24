# CORPO-SECO

Terror de sobrevivência em primeira pessoa, estilo PS1/VHS, inspirado na Puppet Combo
(*Stay Out of the House*, *Nun Massacre*). Um sítio no interior de Minas, 1998, e um morto que a terra não aceitou.

| Menu | Intro no carro |
|---|---|
| ![Menu](docs/screenshots/menu.jpg) | ![Bicho na estrada](docs/screenshots/bicho_na_estrada.jpg) |
| **A senhora na calçada** | **Estrada com curvas** |
| ![Senhora](docs/screenshots/senhora.jpg) | ![Curva](docs/screenshots/curva.jpg) |
| **Borracharia (parte a pé)** | |
| ![Borracharia](docs/screenshots/borracharia.jpg) | |
| **16mm** | **VHS + CRT em 4:3** |
| ![16mm](docs/screenshots/modo_16mm.jpg) | ![VHS CRT 4:3](docs/screenshots/vhs_crt_4x3.jpg) |

- Documento de design: [docs/GDD.md](docs/GDD.md)
- Motor: **Godot 4.8** (renderer Compatibility, roda em PC fraco)
- Tudo é gerado por código: mapa, texturas, modelo do vilão e sons. Não há assets binários.

## Rodar

1. Baixe o Godot 4.8 (versão padrão, não a .NET): https://godotengine.org/download
2. Abra o Godot, clique em **Importar**, escolha o `project.godot` desta pasta.
3. Aperte **F5**.

Pela linha de comando: `godot --path .`

## Gerar o .exe (Windows)

1. No Godot: **Editor → Gerenciar Modelos de Exportação → Baixar e Instalar** (uma vez só).
2. **Projeto → Exportar → Windows Desktop → Exportar Projeto**. O preset já vem pronto e gera
   `build/CorpoSeco.exe` com tudo embutido (um arquivo só).

Pela linha de comando: `godot --headless --export-release "Windows Desktop" build/CorpoSeco.exe`

## Controles

| Ação | Tecla |
|---|---|
| Andar / olhar | WASD / mouse |
| Correr (barulho, estamina) | Shift |
| Agachar (silencioso) | Ctrl ou C |
| Usar / pegar / esconder | E |
| Lanterna (ele te vê de mais longe) | F |
| Sacar revólver / atirar | Q / clique |
| Inventário, objetivos e cartas | Tab |
| Pausa e opções (troca de teclas incluída) | Esc |
| Tela cheia | F11 |

## Opções de vídeo (Esc, mudam na hora)

No modelo dos menus da Puppet Combo:
- **Modo de vídeo**: VHS (fita gravada, com "● REC" depois que o Caio pega a câmera), 16mm (filme antigo:
  sépia, grão, riscos, tremulação), PS1 (baixa resolução, vértices tremendo, dithering) ou Nenhum (imagem limpa).
- **TV de tubo (CRT)**: curvatura, scanlines e cor vazando, combinável com qualquer modo.
- **Proporção**: 4:3 (clássico, com barras) ou 16:9.
- Brilho, sensibilidade do mouse, volume geral e volume da música. As escolhas ficam salvas.

## Salvamento

O jogo salva sozinho ao acordar em cada noite e, dentro da casa, sempre que você pega um item, resolve algo ou
passa um minuto, desde que o Corpo-Seco esteja longe. Durante perseguição ou escondido, não salva. "Continuar"
aparece no menu; o Corpo-Seco recomeça longe. A viagem de carro não é salva. Perder na 5ª captura ou fugir apaga
a partida salva.

## Áudio

Música de suspense, ambiências diferentes para área externa (grilos, sapos, vento), interior (cômodo fechado,
madeira rangendo) e cativeiro (goteira, zumbido da lâmpada), e música de perseguição quando ele te vê.
Tudo sintetizado por código.

## Estrutura

```
project.godot              configuração (autoloads, camadas de física, uniforms globais do shader)
scenes/main.tscn           cena única; o resto é montado por código
scripts/main.gd            pipeline de render, HUD, menus, áudio por ambiente, fluxo do jogo
scripts/title_scene.gd     cena 3D do fundo do menu
scripts/intro/road_intro.gd  intro jogável no carro
scripts/intro/on_foot.gd     parte a pé da intro (pneu furado, borracharia)
scripts/player.gd          jogador (sem head bob), barulho dos passos, arma, esconderijo
scripts/corpo_seco.gd      IA: patrulha, ouve, vê em cone, caça, procura, atordoado
scripts/autoload/game.gd   estado global, barulho, itens, teclas, configurações
scripts/autoload/sfx.gd    síntese de todos os sons
scripts/level/*.gd         sítio, cativeiros, texturas procedurais, interagíveis
shaders/                   PS1 (snap + afim), dithering, VHS/CRT
scripts/save_game.gd       salvamento automático e "Continuar"
scripts/dev/selftest.gd    teste automático de jogabilidade
scripts/dev/save_test.gd   --savetest: joga tudo e continua de cada etapa
```

## Testes

```
godot --headless -- --selftest   (o teste de mouse precisa de janela: rode sem --headless)
```

Roda uma partida de verdade e checa: a intro do carro (pausa de abertura, dirigir na estrada com curvas, parar e conversar com a senhora, pneu furado e parte a pé, o bicho, pegar a câmera, o ataque),
a troca de ambiência, o mouse, o vilão ouvir e investigar barulho, o tiro atordoar e
deixá-lo mais agressivo, ver e caçar o jogador, captura levar ao porão, fuga com o grampo, esconderijo,
pathfinding até dentro da casa, porteira, vitória e game over na 5ª captura.

`godot -- --autoshot` tira prints de alguns pontos do mapa em `user://shots/`.
