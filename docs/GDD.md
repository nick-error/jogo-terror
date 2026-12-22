# CORPO-SECO — Documento de Design (v0.1)

> Terror de sobrevivência em primeira pessoa, estética PS1/VHS, inspirado na Puppet Combo
> (Stay Out of the House como base, objetivos e itens à la Nun Massacre).
> Motor: Godot 4.8. Plataforma: PC (Windows .exe). Duração alvo: ~1h (3-4h para quem joga com cuidado).

## 1. Premissa

**Caio**, 19 anos, grava vídeos explorando lugares abandonados no interior de Minas. Num fórum ele leu
sobre o **Sítio São Bento**, onde "aparece o Corpo-Seco", e vai conferir.

Caio vai à noite, sozinho, de caminhonete emprestada. **Intro jogável:** ele dirige por uma estrada longa e
cheia de curvas (mata dos dois lados, placas, postes piscando que vão ficando queimados). No meio do caminho,
uma **senhora na calçada** de uma casinha de beira de estrada. O carro encosta e Caio pergunta do sítio.
Ela se assusta com o nome, conta a lenda (Bento batia na própria mãe; quando morreu, a terra não quis o
corpo e cuspiu de volta, e desde então ele anda pela mata e leva quem passa da porteira), aponta de volta
para a cidade e avisa: "se ver ele no caminho, não para o carro". Entra em casa e apaga a luz.
**Pneu furado (parte a pé, ~5 min):** depois da placa "NÃO PARE À NOITE", uma tábua cheia de pregos
atravessada na pista fura o pneu. Na caçamba está o estepe, mas não o macaco nem a chave de roda.
Caio volta a pé, de lanterna, ~120 m até a **Borracharia do Zé**, abandonada (barulho no mato no caminho).
Lá: a chave de roda está na bancada; o escritório tem um cadeado novo; a chave está pendurada nos fundos,
na casinha de um cachorro que não está lá (ao pegar, o Corpo-Seco aparece parado na beira do mato e some).
No escritório: calendário parado em 1987, recorte de jornal sobre desaparecidos na estrada, e o macaco
(pneus despencam no galpão). Na volta, um veado cruza a estrada na frente dele. Durante a troca do pneu,
passos no asfalto atrás dele. Ele não olha. Volta para o carro.
O Corpo-Seco não ataca nessa parte: é só presença.

Caio segue, avista a chácara e dá de cara com uma figura parada no meio da pista: o carro para.
Abaixa para pegar a câmera no banco (a partir daqui ele está gravando: daí o filtro VHS com "REC"). Quando
levanta, a estrada está vazia e o motor morre. Segundos depois a janela do motorista explode e ele é puxado.
Acorda no porão (1ª noite). A caminhonete foi levada para dentro do sítio, sem chave e sem gasolina, e a
porteira está acorrentada **por dentro**.

### O vilão
O **Corpo-Seco** não mata na hora. Ele *seca* as pessoas aos poucos, como seca as plantas onde pisa.
Quando te pega, te arrasta para um dos seus **cativeiros** e volta mais tarde para "beber". Cada vez que
você é pego, perde um pouco de si (mecânica: as capturas são contadas; a 5ª é o fim). Ele é invencível:
balas apenas o derrubam por 3-4 segundos, e o barulho o deixa mais agressivo.

Tom: seco, sujo, solitário. Pouca explicação, bilhetes curtos, nada de cutscenes longas.
Violência sugerida: tela vermelha, sangue em pixel que some. Sem gore explícito.

## 2. Pilares
1. **Som é perigo.** Correr, atirar, pisar em vidro, quebrar tábua: tudo emite barulho que ele ouve.
2. **Você é fraco.** Sem barra de vida, sem combate de verdade. A arma é uma fuga desesperada.
3. **Perder não reinicia, piora.** Capturas te mandam para cativeiros novos e o vilão fica mais agressivo.
4. **Curto e denso.** Mapa pequeno, conhecido aos poucos, rejogável com itens em posições aleatórias.

## 3. Controles
| Ação | Tecla |
|---|---|
| Andar | WASD |
| Olhar | Mouse (sem head bob) |
| Correr (barulhento, estamina) | Shift |
| Agachar (silencioso, mais lento) | Ctrl / C |
| Interagir / pegar / esconder | E |
| Lanterna | F |
| Sacar/guardar revólver | Q |
| Atirar | Botão esquerdo |
| Inventário/objetivos | Tab |
| Largar item / reler cartas (no inventário) | G / L |
| Pausa e opções | Esc |
| Tela cheia | F11 ou Alt+Enter |

As teclas podem ser trocadas em Opções > Controles.

## 4. Sistemas

### 4.1 Barulho (núcleo)
`Game.emit_noise(posição, raio)`. O Corpo-Seco ouve se estiver dentro do raio × sua audição.
| Fonte | Raio |
|---|---|
| Passo agachado | 0 m |
| Passo andando | 4 m |
| Passo correndo | 13 m |
| Pisar em caco de vidro | 15 m |
| Cortar corrente / quebrar tábua | 25 m |
| Tiro | 60 m (o mapa inteiro, praticamente) |

### 4.2 Corpo-Seco (IA)
Estados: **Patrulha** (rota entre pontos do sítio) → **Investigar** (vai até o último barulho) →
**Caçar** (te viu: corre atrás) → **Procurar** (perdeu de vista: vasculha a área) → volta a patrulhar.
- Visão em cone (~110°), bloqueada por paredes **e pelo milharal**. Alcance maior se sua lanterna estiver ligada,
  menor se você estiver agachado no escuro.
- **Esconderijos** (guarda-roupa, caixa d'água vazia): se ele não te viu entrar, ele passa reto.
- **Atordoado**: um tiro o derruba por 3,5 s. Ao levantar, ganha +1 de agressividade (mais rápido, ouve mais longe).
- Agressividade também sobe a cada noite.

### 4.3 Capturas, noites e cativeiros
- A captura da intro conta como a 1ª: a noite 1 começa no porão.
- Ser pego = tela preta, "NOITE N", você acorda no próximo cativeiro.
- 4 cativeiros, cada um com uma fuga diferente (item + saída). A 5ª captura é game over.
- Os itens de missão que você já tinha ficam com você (o progresso não some, só o tempo e a segurança).

| # | Cativeiro | Fuga |
|---|---|---|
| 1 | Porão da casa | Achar um grampo, abrir o cadeado da grade |
| 2 | Chiqueiro fechado | Achar o pé de cabra, arrancar as tábuas (barulho!) |
| 3 | Cisterna seca | Achar a corda, subir pelo alçapão |
| 4 | Cripta da capela | Achar a chave enferrujada, abrir o portão de ferro |

**Salvamento:** automático, sem aviso na tela para não quebrar a tensão (a pausa diz há quanto tempo salvou). Só
salva com o Corpo-Seco longe e sem perseguição, então nunca volta para uma morte certa. Ser capturado grava a noite
perdida: recarregar não desfaz a captura. A 5ª captura apaga a partida.

### 4.4 Arma
Revólver velho no paiol. Munição rara (1-2 balas por caixa, caixas em pontos aleatórios).
Atirar atordoa 3,5 s e faz o barulho mais alto do jogo.

### 4.5 Objetivo da fatia vertical (demo, 10-15 min)
Fugir do sítio com a caminhonete:
1. **Chave da caminhonete** (casa sede)
2. **Galão de gasolina** (chiqueiro/galinheiro)
3. **Alicate de corte** (paiol) → cortar a corrente da porteira (barulho alto)
4. Entrar na caminhonete com chave + galão → fim da demo.

Os itens sorteiam entre 2-3 posições possíveis a cada partida.

### 4.6 Tensão (rodada 21)
O medo vem antes do grito. Referência de técnica: *Stay Out of the House* e *Nun Massacre*.
- **Diretor** (`scripts/diretor.gd`): escolhe a próxima parada da patrulha. Calmaria longa → cômodo vizinho ao
  do jogador ou tocaia. Fim de caçada → 30 s de folga, ele vai para longe. Nunca teletransporta.
- **Tocaia** (`S.LURK`): parado e calado no escuro por 14 a 24 s.
- **Encarar**: a mais de 5 m ele para e te encara (até ~1,1 s) antes de gritar. Sair da vista nesse tempo faz ele
  ir ver em silêncio. Até 5 m o grito é na hora.
- **Porta**: fechada na cara dele durante a caçada, segura 1,1 s de murros.
- **Esconderijo**: chance de 20% de abrir um (inalterada). Se não abrir, 40% de parar na frente do seu, encarar e sair.
  O esconderijo mais usado pesa mais no sorteio dos 20%.
- **Tiro**: ao levantar ele vai para onde você estava na hora do tiro, não para onde você está.
- **Agressividade**: conta até 6 (antes não tinha teto).
- **Captura**: cara a cara, corte para o preto, arrastado pelo corredor, próximo cativeiro. Na 5ª, só o preto.
- **Casa** (`casarao_sustos.gd`): luz e lanterna falham com ele a menos de 7 m (com alarmes falsos raros), até 2 portas
  que abrem sozinhas por partida, manequim que troca de lugar quando ninguém vê.
- **Sem trava**: acabaram todas as balas com o cadeado do lacrado fechado → surge outra caixa. O pé de cabra do jogador
  não se gasta no cativeiro, e o que ele largar lá volta com ele.

## 5. Mapa — Sítio São Bento (~100 × 100 m)
- **Porteira** (sul) + caminhonete parada.
- **Casa sede** (centro-norte): sala, cozinha, quarto com guarda-roupa (esconderijo).
- **Paiol** (leste): revolver, alicate.
- **Chiqueiro/galinheiro** (oeste): galão.
- **Milharal** (sudoeste): bloqueia a visão dele, ótimo para fugir, mas tem cacos de garrafa.
- **Poço** (centro), **capela e covas** (noroeste): a cova aberta de onde ele saiu.
- Cerca alta em volta. Neblina e escuridão; a lanterna é sua melhor amiga e sua pior inimiga.

## 6. Estética
- Render em baixa resolução (padrão 320×180 esticado, sem filtro), vértices "tremendo" (snap), mapeamento afim
  de textura, dithering e paleta reduzida.
- **Opções de vídeo estilo Puppet Combo, em tempo real**: modo VHS / 16mm / PS1 / Nenhum, CRT
  (curvatura, scanlines, cor vazando) e proporção 4:3 / 16:9.
- Menu com cena 3D ao fundo (a casa, ele na varanda, mudando de lugar); a história fica na tela preta.
- Áudio por contexto: música de suspense, ambiências externa/interna/cativeiro, música de perseguição.
- Texturas e sons gerados por código (ruído procedural, síntese simples). Podem ser trocados por assets melhores depois.

## 7. Escopo / próximos passos
- [x] v0.1 fatia vertical: sítio, IA de barulho/visão, itens, arma, esconderijo, 4 cativeiros, filtros, capturas.
- [ ] Bilhetes de história espalhados (lore do Bento e da mãe).
- [ ] Modelo e animação melhores do Corpo-Seco; sons gravados/tratados.
- [ ] Portas que rangem, gavetas, chaves de cômodos.
- [ ] Segunda área (a capela por dentro) e final verdadeiro (enterrar o corpo em terra consagrada?).
- [ ] Balanceamento de dificuldade com playtests.
