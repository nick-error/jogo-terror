# O que falta para lançar na Steam

Regras conferidas em 22/12/2026 na documentação do Steamworks (links no fim).

## Só o Nick pode fazer
- Criar a conta Steamworks com nome legal, conta bancária no mesmo nome e questionário de imposto (a verificação leva de 2 a 7 dias úteis).
- Pagar a taxa de US$ 100 por jogo. Depois do pagamento há 30 dias de espera antes de poder lançar.
- Deixar a página "Em breve" no ar por pelo menos 2 semanas. A revisão da página e do jogo leva de 1 a 5 dias.
- Preencher o questionário de conteúdo: violência, sangue, animal ferido, cativeiro.
- Declarar o uso de IA. Código, imagens, sons e textos deste jogo foram feitos com IA, e a Valve pede isso para o conteúdo que o jogador consome.
- Confirmar de onde veio o áudio do grito (assets/audio/grito_*.wav). Se não for gravação própria ou som com licença, precisa ser trocado antes de vender.
- Decidir preço, nome final e se sai como demo ou jogo completo.

## Falta no jogo
- Inglês. Os textos estão escritos direto no código, em português.
- Controle (gamepad). Os minijogos usam arrastar com o mouse e precisam de outra versão para o analógico.
- Volume de efeitos separado, quando os canais novos de áudio entrarem.
- Trocar `DEV_KEYS` para false em scripts/autoload/game.gd (desliga o F9 que congela o Corpo-Seco).
- Guardar configurações em pasta própria (`use_custom_user_dir`) para a nuvem da Steam. Muda a pasta dos prints de teste.
- Mudou a planta, os sorteios ou os puzzles depois do lançamento? Somar 1 em `SaveGame.FORMAT`: partidas salvas antigas deixam de aparecer no menu em vez de abrir erradas.
- Integração com a Steam (conquistas, nuvem): exige o número do jogo, que só existe depois da taxa.

## Artes da página
- Cápsulas: 920x430, 462x174, 1232x706 e 748x896.
- No mínimo 5 prints de 1920x1080, com 4 marcados como adequados para todas as idades.

## Fontes
- https://partner.steamgames.com/doc/gettingstarted/onboarding
- https://partner.steamgames.com/doc/gettingstarted/contentsurvey
- https://partner.steamgames.com/doc/store/assets/standard
