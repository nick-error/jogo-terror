# CORPO-SECO

Terror de sobrevivência em primeira pessoa, estilo PS1/VHS, inspirado na Puppet Combo
(*Stay Out of the House*, *Nun Massacre*). Um sítio no interior de Minas, 1998, e um morto que a terra não aceitou.

![Casa sede](docs/screenshots/casa.jpg)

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
| Objetivos | Tab |
| Pausa e filtros | Esc |

## Filtros (menu de pausa, mudam na hora)

Resolução interna (120p a nativa), vértices tremendo, textura afim, dithering, fita VHS, TV de tubo (CRT),
brilho, sensibilidade e volume. As escolhas ficam salvas.

## Estrutura

```
project.godot              configuração (autoloads, camadas de física, uniforms globais do shader)
scenes/main.tscn           cena única; o resto é montado por código
scripts/main.gd            pipeline de render, HUD, menus, fluxo (título → noites → fim)
scripts/player.gd          jogador (sem head bob), barulho dos passos, arma, esconderijo
scripts/corpo_seco.gd      IA: patrulha, ouve, vê em cone, caça, procura, atordoado
scripts/autoload/game.gd   estado global, barulho, itens, teclas, configurações
scripts/autoload/sfx.gd    síntese de todos os sons
scripts/level/*.gd         sítio, cativeiros, texturas procedurais, interagíveis
shaders/                   PS1 (snap + afim), dithering, VHS/CRT
scripts/dev/selftest.gd    teste automático de jogabilidade
```

## Testes

```
godot --headless -- --selftest
```

Roda uma partida de verdade sem gráficos e checa: o vilão ouvir e investigar barulho, o tiro atordoar e
deixá-lo mais agressivo, ver e caçar o jogador, captura levar ao porão, fuga com o grampo, esconderijo,
pathfinding até dentro da casa, porteira, vitória e game over na 5ª captura.

`godot -- --autoshot` tira prints de alguns pontos do mapa em `user://shots/`.
