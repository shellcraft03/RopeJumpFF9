[English](README.md) | [Português (Brasil)](README.pt-BR.md)

# FINAL FANTASY IX — Pular corda

Uma ferramenta de automação em Python para o troféu **Hail to the King** de FINAL FANTASY IX. Ela calcula os momentos de cada salto no minijogo de pular corda do Vivi a partir de regras extraídas da edição Steam e envia os comandos pelo aplicativo oficial PS Remote Play no Android.

O projeto não modifica o jogo, não lê a memória do PS5, não instala modificações no console nem analisa vídeo durante uma tentativa.

## Sumário

- [Primeiros passos](#primeiros-passos)
- [Como usar](#como-usar)
- [Por que usar o Remote Play no Android?](#por-que-usar-o-remote-play-no-android)
- [Extração de dados e scripts de origem](#extração-de-dados-e-scripts-de-origem)
- [O modelo determinístico](#o-modelo-determinístico)
  - [Agendamento absoluto e referência CSV](#agendamento-absoluto)
- [Comparação com Septomor e QueueTip](#comparação-com-septomor-e-queuetip)
- [Adaptação do algoritmo para outro método de entrada](#adaptação-do-algoritmo-para-outro-método-de-entrada)
- [Limitações e solução de problemas](#limitações-e-solução-de-problemas)
- [Agradecimentos e referências](#agradecimentos-e-referências)

## Primeiros passos

### Requisitos

- Um PS5 ou PS4 com FINAL FANTASY IX instalado e o Uso remoto habilitado.
- Um PC com Windows e Python 3.11 ou mais recente.
- Um celular ou tablet Android com o [aplicativo oficial PS Remote Play](https://www.playstation.com/en-us/support/games/playstation-remote-play-on-mobile-devices/).
- Um cabo USB de dados entre o dispositivo Android e o PC, além de uma conexão de rede estável entre o Android e o console. Recomenda-se conectar o console à rede por cabo.
- [Android SDK Platform Tools](https://developer.android.com/tools/releases/platform-tools), que fornece o `adb`.

Abra o PowerShell no diretório do repositório:

```powershell
python --version
```

O script usa apenas a biblioteca padrão do Python; não é necessário instalar pacotes com pip. O **executável ADB precisa ser instalado separadamente**.

### Configurar o Android e o ADB

#### 1. Baixar e verificar o ADB no Windows

O ADB está incluído no **SDK Platform-Tools**; não é necessário instalar o Android Studio. Estas instruções usam o caminho completo do executável, portanto **configurar o PATH é opcional**.

1. Abra a [página oficial de download do Platform-Tools](https://developer.android.com/tools/releases/platform-tools), selecione **Download SDK Platform-Tools for Windows** e siga as instruções de download.
2. Clique com o botão direito no ZIP baixado e selecione **Extrair Tudo**. Mova a pasta `platform-tools` extraída inteira para `C:\Android`, criando esse diretório se necessário. Mantenha os arquivos juntos, em vez de mover apenas o `adb.exe`.
3. No Explorador de Arquivos, confirme que o `adb.exe` está em `C:\Android\platform-tools\adb.exe`. Se escolher outro diretório, substitua esse caminho em todos os comandos abaixo.
4. Abra o PowerShell e execute:

   ```powershell
   & "C:\Android\platform-tools\adb.exe" version
   ```

A saída deve incluir `Android Debug Bridge version` e informações de versão. Isso confirma que o ADB funciona no PC; o celular ainda não precisa estar conectado. No PowerShell, o `&` antes do caminho de um executável entre aspas serve para executar esse programa.

#### 2. Habilitar a depuração USB no Android

1. Abra **Configurações → Sobre o telefone** e procure **Número da versão**, às vezes dentro de **Informações do software**.
2. Toque **sete vezes em Número da versão** e informe o código de desbloqueio do celular, se solicitado.
3. Volte às configurações, localize **Opções do desenvolvedor** e habilite **Depuração USB**.

Os nomes e a localização dos menus variam conforme o fabricante. Consulte o [guia oficial das opções do desenvolvedor](https://developer.android.com/studio/debug/dev-options) se não os encontrar.

#### 3. Conectar e autorizar o celular

1. Conecte o celular desbloqueado ao PC com um **cabo USB de dados**. Nesta configuração inicial, deixe conectado apenas o dispositivo Android que será usado e feche eventuais emuladores de Android.
2. No PowerShell, execute:

   ```powershell
   & "C:\Android\platform-tools\adb.exe" devices
   ```

3. No celular, aceite a solicitação **Permitir depuração USB?** referente ao seu PC. No seu próprio computador de confiança, você também pode marcar **Sempre permitir a partir deste computador**. Depois, execute novamente o mesmo comando. A [documentação do ADB](https://developer.android.com/tools/adb) explica essa autorização e os estados do dispositivo.
4. Confirme que o número de série do celular aparece seguido de **`device`**:

   ```text
   List of devices attached
   YOUR_DEVICE_SERIAL    device
   ```

`YOUR_DEVICE_SERIAL` é um exemplo: a saída real mostra o identificador do seu dispositivo. Quando ele aparecer como `device`, instale ou abra o aplicativo oficial PS Remote Play no Android, entre na sua conta, conecte ao console e confira se os controles na tela funcionam.

#### Se o ADB não detectar ou autorizar o celular

| O que aparece | O que verificar |
| --- | --- |
| O PowerShell não encontra `adb.exe` | Confira o diretório de extração e o caminho completo. Use o `&` e as aspas mostrados acima. |
| Apenas `List of devices attached`, sem um dispositivo abaixo | Desbloqueie o celular, confirme que a depuração USB está habilitada e teste outro cabo de dados ou outra porta USB. Se necessário, instale o [driver USB do fabricante](https://developer.android.com/studio/run/oem-usb). |
| `unauthorized` | Aceite a solicitação de depuração no celular. Se ela não aparecer, reconecte o cabo USB com a tela desbloqueada. |
| `offline` | Reconecte o celular e reinicie o servidor ADB com os comandos abaixo. |
| Mais de um dispositivo ou emulador | Desconecte os dispositivos extras e feche os emuladores antes de continuar. |

Se a conexão continuar como `offline` ou o ADB parar de responder, interrompa qualquer tentativa de pular corda em execução e reinicie o servidor:

```powershell
& "C:\Android\platform-tools\adb.exe" kill-server
& "C:\Android\platform-tools\adb.exe" start-server
& "C:\Android\platform-tools\adb.exe" devices
```

Aguarde o celular aparecer como **`device`** antes de testar o script de pular corda.

<details>
<summary>Opcional: adicionar o ADB ao PATH</summary>

O PATH é a lista de diretórios em que o Windows procura programas quando você digita um comando. Adicionar o Platform-Tools permite usar `adb` em vez do caminho completo.

1. No menu Iniciar do Windows, pesquise por **Editar variáveis de ambiente para sua conta** e abra essa opção.
2. Nas variáveis do seu usuário, selecione **Path → Editar → Novo**.
3. Adicione `C:\Android\platform-tools` (o diretório que contém `adb.exe`, não o executável). Mantenha as entradas existentes e confirme as janelas.
4. Feche e abra novamente o PowerShell e confira:

   ```powershell
   adb version
   adb devices
   ```

Depois disso, você pode omitir `--adb` ao executar `rope_jumper.py`. Os comandos com caminho completo deste guia continuam funcionando.

</details>

O cabo USB é usado pelo ADB para conectar o PC ao celular. Já a sessão do Remote Play entre o celular e o console usa a rede. Não é necessário fazer root no celular, emular um DualSense nem usar um cliente de Remote Play de terceiros.

<p align="center">
  <a href="Images/architecture.svg">
    <img src="Images/architecture.svg" alt="Caminho dos comandos do Python ao PS5 por ADB, Android e PS Remote Play" width="100%">
  </a>
  <br>
  <em>Arquitetura de entrada. O USB conecta o PC ao Android; a rede conecta o Remote Play ao console. O vídeo é acompanhado manualmente e não alimenta o agendador. O retorno do ADB confirma a conclusão local, não a aceitação pelo jogo.</em>
</p>

### Encontrar as coordenadas do botão virtual X

O script toca no botão virtual X na tela do Android. As coordenadas dependem do dispositivo, da orientação, da resolução da tela e da disposição dos controles.

Uma forma prática de encontrá-las é habilitar temporariamente **Localização do ponteiro** nas opções do desenvolvedor do Android. Toque no centro do botão virtual X e anote os valores X e Y da tela. Depois, desative a sobreposição do ponteiro e mantenha a mesma orientação e disposição dos controles ao executar o script.

As coordenadas padrão, `811, 1664`, são do celular usado no teste original. Elas não são universais. Confira as coordenadas do seu dispositivo antes de começar.

Verifique se um único comando funciona em uma tela segura do jogo, como a posição inicial do minijogo:

```powershell
& "C:\Android\platform-tools\adb.exe" shell input swipe 811 1664 811 1664 133
```

Substitua os dois pares de coordenadas pelos seus valores. Esse comando mantém um toque parado por **133 ms**, sem deslizar. O aplicativo PS Remote Play o converte em um pressionamento de botão do controle. Se isso não provocar a ação esperada, resolva o problema de coordenadas ou de entrada antes de testar o algoritmo.

## Como usar

1. Leve Vivi até as meninas que pulam corda em Alexandria.
2. Aceite o desafio e avance o diálogo manualmente até o contador mostrar **0** e o balão de exclamação acima do Vivi indicar que o jogo está pronto para o primeiro salto.
3. Deixe o aplicativo oficial PS Remote Play em primeiro plano no celular, com o botão virtual X visível.
4. No PowerShell, abra o diretório do repositório (a pasta que contém `rope_jumper.py`) e execute o script. Use as coordenadas do seu botão e, se necessário, substitua o caminho do ADB:

   ```powershell
   python rope_jumper.py --adb "C:\Android\platform-tools\adb.exe" --x 811 --y 1664
   ```

5. Pressione Enter no terminal para iniciar uma contagem regressiva de cinco segundos. Não pressione X por conta própria nem interaja com o celular durante a tentativa.
6. Observe o jogo. Se Vivi tropeçar, surgir um diálogo ou você alcançar a pontuação desejada, interrompa o programa imediatamente com **F9**, **Q**, **Esc** (com o terminal do Windows em foco) ou **Ctrl+C**. O script não detecta automaticamente o troféu nem o fim de uma rodada.
7. Reinicie o minijogo manualmente pelo celular. Volte à posição inicial com o contador em zero e pressione Enter na solicitação do script para tentar novamente, ou Q para sair.

Uma sequência normal de 1.000 saltos leva cerca de **6 minutos e 55 segundos** a partir do primeiro comando, chamado **X0**.

### Opções de linha de comando

| Opção | Padrão | Finalidade |
| --- | --- | --- |
| `--x` | `811` | Coordenada X do botão virtual X |
| `--y` | `1664` | Coordenada Y do botão virtual X |
| `--delay` | `5` | Contagem regressiva antes do primeiro comando, em segundos |
| `--adb` | `adb` | Nome do executável ADB ou seu caminho completo |
| `--serial` | Seleciona automaticamente o único dispositivo autorizado | Selecionar um dispositivo Android específico |

Por exemplo:

```powershell
python rope_jumper.py --adb "C:\Android\platform-tools\adb.exe" --x 811 --y 1664 --delay 10
python rope_jumper.py --adb "C:\Android\platform-tools\adb.exe" --serial YOUR_DEVICE_SERIAL --x 811 --y 1664
python rope_jumper.py --help
```

## Por que usar o Remote Play no Android?

### PS Remote Play oficial no PC

O projeto começou com tentativas de usar os scripts em AutoHotkey de Septomor e QueueTip no Windows. Eles não funcionaram de forma confiável na minha configuração: o aplicativo oficial Remote Play para PC travava ao ser usado com AutoHotkey. Em testes posteriores, eventos de teclado gerados por Python também não acionaram o botão X no aplicativo, embora o teclado físico funcionasse.

Os mesmos eventos de teclado eram reconhecidos por outros aplicativos do Windows, como o Bloco de Notas. Isso indicava que os comandos estavam sendo gerados, mas não eram aceitos pelo Remote Play. Um mecanismo contra automação é uma hipótese plausível, mas a causa exata não foi confirmada.

### Chiaki e integração direta com Python

Em seguida, experimentei o [Chiaki-ng](https://github.com/chiaki-ng/chiaki-ng), primeiro pelo aplicativo de desktop e depois pelas interfaces nativas para Python fornecidas pelo [chiaki-lib](https://github.com/Rothen/chiaki-lib).

Desenvolvi várias versões experimentais com captura de tela por MSS e DXcam, detecção do balão de exclamação e da sombra, busca adaptativa de intervalos e otimização individual de saltos.

Algumas tentativas ultrapassaram bastante os 100 saltos, mas configurações aparentemente idênticas podiam falhar nos primeiros saltos. Isso persistiu com uma conexão cabeada entre PC e PS5 e com o modelo de temporização mais preciso.

Depois de compreender a lógica do minijogo pela extração e análise dos scripts (*data mining*), desenvolvi um modelo matemático que calcula cada janela de autorização e mira seu centro. Com o estado inicial correto, o relógio validado e a entrega regular dos comandos, a expectativa era alcançar os 1.000 saltos já na primeira tentativa: a sequência é determinística a partir do primeiro comando aceito, sem necessidade de procurar novos valores de temporização a cada execução.

Eu também havia testado a latência das minhas conexões cabeadas. As medições eram bastante consistentes, com variações muito menores que a margem disponível nas janelas de autorização. Como um atraso constante se cancela nos tempos relativos ao primeiro comando, a estabilidade observada na rede não parecia explicar as falhas que continuavam ocorrendo com o Chiaki.

Essa combinação me levou a suspeitar que o caminho de envio de comandos pelo Chiaki não oferecia a confiabilidade necessária na minha configuração. Passei a concentrar a investigação na entrega dos comandos ao console, em vez de continuar alterando os parâmetros do modelo. Os testes de rede não mediam todo o percurso até o reconhecimento do botão pelo jogo, portanto essa é uma inferência dos resultados, não a identificação de um defeito específico no Chiaki. Um único comando atrasado ou não reconhecido basta para encerrar o desafio.

Como ilustração, se o Chiaki entregar cada comando ao PS5 no momento correto com uma probabilidade de 99%, a chance de alcançar 1.000 saltos será de apenas cerca de 0,0043%, supondo falhas independentes entre os comandos.

### O experimento bem-sucedido

O aplicativo oficial PS Remote Play para Android aceitou toques parados enviados por ADB. Isso retirou do experimento a injeção problemática de teclado no PC e o transporte de Remote Play de terceiros.

| Método de entrada | Resultado observado |
| --- | --- |
| Tentativas com Chiaki | Muito variável; ocasionalmente mais de 100 saltos |
| Remote Play oficial no Android | Mais de 2.000 saltos consecutivos; tentativa encerrada manualmente |

A tentativa foi interrompida após superar 2.000 saltos, sem falha. Esse resultado foi considerado suficiente para validar o modelo na configuração testada.

## Extração de dados e scripts de origem

### Encontrando a lógica real do jogo

Depois de muitas versões de teste sem sucesso, decidi investigar a lógica do minijogo diretamente. Usei o **[Hades Workshop](https://github.com/Tirlititi/Hades-Workshop)**, criado por **Tirlititi**, para extrair os scripts de field events da edição Steam de FINAL FANTASY IX. Assim, pude estudar as regras do jogo em vez de continuar estimando intervalos a partir de vídeos.

No Hades Workshop, abra o jogo da Steam, selecione **Environment → Fields**, examine Alexandria/Square (field de ID 103) e use o recurso de exportação de scripts de field. Os arquivos de texto exportados contêm um cabeçalho que identifica o ID real do field.

Os scripts relevantes no arquivo exportado eram:

| Arquivo exportado | ID do field / local | Funções de interesse |
| --- | --- | --- |
| `scripts_25.txt` | 103 — Alexandria/Square | `Alexandrian_GirlB_SpeakBTN`, `Jump_Rope_Init`, `Jump_Rope_Loop`, `Vivi_12` |
| `scripts_662.txt` | 2456 — Alexandria/Steeple | `Alexandrian_GirlB_SpeakBTN`, `Jump_Rope_Init`, `Jump_Rope_Loop`, `Vivi_15`, `Eiko_15` |

O script da praça é a fonte principal para o minijogo no início do jogo. O script da torre permite conferir as mesmas regras fundamentais no local disponível mais adiante. Os nomes dos arquivos exportados podem variar conforme a ferramenta ou a configuração de exportação; identifique os fields pelo ID e as funções pelo nome.

As variáveis globais relevantes nessas exportações são:

| Significado | Alexandria/Square | Alexandria/Steeple |
| --- | --- | --- |
| Fase atual da corda | `VAR_GlobInt16_37` | `VAR_GlobInt16_53` |
| Fase anterior da corda | `VAR_GlobInt16_39` | `VAR_GlobInt16_55` |
| Estado do minijogo | `VAR_GlobUInt8_41` | `VAR_GlobUInt8_57` |
| Indicador de autorização de salto | `VAR_GlobUInt8_42` | `VAR_GlobUInt8_58` |
| Contador de saltos | `VAR_GlobInt24_43` | `VAR_GlobInt24_59` |
| Incremento de fase | `VAR_GlobUInt8_46` | `VAR_GlobUInt8_62` |
| Parâmetro de duração da animação do salto | `VAR_GlobUInt8_47` | `VAR_GlobUInt8_63` |
| Indicador de velocidade alternada | `VAR_GlobUInt8_48` | `VAR_GlobUInt8_64` |

O arquivo `Assembly-CSharp.dll` também foi obtido da instalação Steam durante a investigação do tratamento de entradas e da temporização do motor do jogo. O agendamento final, porém, resulta da lógica dos scripts de field somada à validação experimental do relógio.

O repositório publica apenas a automação escrita de forma independente e uma descrição das descobertas. Não inclui os scripts do jogo, a DLL, os recursos do jogo nem o próprio jogo extraído. Você não precisa ter a edição Steam para executar a automação no PS5.

## O modelo determinístico

### Fase da corda e autorização

A descoberta central foi que o minijogo é uma máquina de estados discreta, e não um temporizador que precisa ser estimado pela altura da corda ou pelo aparecimento do balão de exclamação.

Os scripts de field mantêm um contador de fase, que representa a posição da corda no ciclo. Ele avança um valor inteiro a cada atualização lógica, chamada de **tick**, e volta a zero ao atingir ou ultrapassar 160. A pontuação aumenta ao cruzar a fase 88, desde que o salto tenha sido autorizado. Esse cruzamento consome a autorização.

Durante o minijogo, um evento do botão de confirmação pode autorizar o próximo salto enquanto a fase estiver abaixo de 80. Como o script verifica a autorização existente, um pressionamento adicional no momento errado pode cancelá-la. O balão de exclamação e a animação do personagem são indicadores úteis, mas não revelam diretamente o estado interno do jogo.

Em particular:

- O jogador deve iniciar a sequência com um pressionamento de confirmação, chamado **X0**.
- Depois que o primeiro salto for contado, simule cada ciclo seguinte e identifique os ticks nos quais um novo salto pode ser autorizado.
- Use apenas uma ação intencional de pressionar e soltar o botão por janela; evite pressionamentos repetidos às cegas.
- Mire no ponto médio dos ticks válidos para maximizar a margem até as duas bordas da janela.


Em um ciclo regular com incremento fixo de fase `Δ`, o número de ticks entre reinícios é `ceil(160 / Δ)`. O diagrama abaixo ilustra a **velocidade inicial: 8 unidades de fase por tick enquanto a pontuação atual está entre 0 e 19**, antes de contabilizar o 20º salto. Ele mostra um ciclo regular sem transição de velocidade: um ciclo completo leva **20 ticks**. Com o relógio de **30000/1001 Hz** do modelo, cada tick dura **1001/30000 de segundo**, portanto esse ciclo dura **667,333… ms**.

<p align="center">
  <a href="Images/rope-phase-cycle.svg">
    <img src="Images/rope-phase-cycle.svg" alt="Exemplo da velocidade inicial com pontuação atual de 0 a 19, excluindo o ciclo de transição: 20 ticks com incremento 8, autorização de X nos ticks 0 a 9, alvo no tick 4,5 e reinício no tick 20, usando o relógio de 30000/1001 Hz do modelo" width="100%">
  </a>
  <br>
  <em>Ciclo regular na velocidade inicial, antes da transição aos 20 saltos. Os pontos verdes indicam os ticks permitidos, com fase abaixo de 80; o losango azul marca o centro deles, no tick local 4,5 (150,150 ms após o reinício). A fase 80 fecha a janela, e atingir 160 faz a fase voltar a zero. Um novo X aceito ativa o indicador de autorização; o cruzamento que contabiliza o salto consome essa autorização.</em>
</p>

Aqui, **o tick local 0 é um reinício do ciclo, não X0**, e a tentativa é considerada em andamento e ainda válida. Os valores de fase são mostrados após cada atualização simulada. A fase atinge 88 no tick local 11; como `command_windows()` verifica o cruzamento de pontuação antes do próximo avanço de fase, contabiliza esse salto no início do tick 12. O contador de fase e o indicador de autorização são variáveis distintas: em Alexandria/Square, são `VAR_GlobInt16_37` e `VAR_GlobUInt8_42`, respectivamente.

**Ao contabilizar o 20º salto, o incremento passa para 10**, e os ciclos regulares seguintes levam **16 ticks (533,866… ms)**. O ciclo que contém essa transição não é representado pelo exemplo de incremento fixo acima. As faixas posteriores voltam a alterar a duração do ciclo e os ticks permitidos; o relógio do modelo permanece em **30000/1001 Hz** durante todo o minijogo.

### Incrementos de fase e mudanças de velocidade

| Pontuação atual de saltos bem-sucedidos | Incremento de fase por tick | Duração regular do ciclo | Duração do ciclo a 30000/1001 Hz |
| --- | ---: | ---: | ---: |
| 0–19 | 8 | 20 ticks | 667,333… ms |
| 20–49 | 10 | 16 ticks | 533,866… ms |
| 50–99 | 12 | 14 ticks | 467,133… ms |
| 100–199 | 13 | 13 ticks | 433,766… ms |
| 200–299 | Alterna entre 13 e 17 | Alterna entre 13 e 10 ticks | 433,766… / 333,666… ms |
| A partir de 300 | 14 | 12 ticks | 400,4 ms |

As durações regulares dos ciclos resultam do número de avanços inteiros de fase necessários para alcançar o limiar de reinício. Na seção alternada, o incremento muda na transição entre ciclos conforme a paridade da pontuação.

**As durações dos ciclos nem sempre são iguais aos intervalos entre os centros de janelas de entrada consecutivas.** Em uma transição de velocidade, a nova janela pode se deslocar dentro do ciclo. A seção alternada, por exemplo, tem intervalos entre centros de 367,033… e 400,4 ms, em vez das durações brutas dos ciclos de 333,666… e 433,766… ms.

O simulador considera esses efeitos em vez de usar um intervalo constante por faixa de pontuação. Por isso, simplesmente mudar o ritmo quando o contador chega a 20, 50, 100, 200 ou 300 não equivale exatamente a simular o jogo.

<p align="center">
  <a href="Images/authorization-windows.svg">
    <img src="Images/authorization-windows.svg" alt="Ticks permitidos e centros programados nas transições de velocidade e na seção alternada" width="100%">
  </a>
  <br>
  <em>Previsão do modelo: janelas de autorização e seus centros. Cada linha tem sua própria origem temporal e usa a mesma escala. As pontuações indicam a contagem antes da próxima entrada; as setas medem intervalos entre centros, não ciclos completos da corda.</em>
</p>

### O relógio de 29,97 Hz

Cada atualização lógica corresponde a **exatamente 1001/30000 de segundo** (33,366666… ms) no modelo. O cálculo usa a frequência racional 30000/1001 Hz, sem arredondá-la para 29,97.

#### De onde veio 30000/1001?

Duas investigações independentes levaram ao modelo: o motor de eventos do jogo na Steam estabeleceu a lógica nominal baseada em ticks, enquanto medições do vídeo do PS5 estabeleceram uma frequência candidata em tempo real.

- **Inspeção do motor (Steam `Assembly-CSharp.dll`):** a operação WAIT de `EBin` no interpretador de eventos, com argumento 1, suspende a execução até o próximo tick lógico de eventos, e `ETb.KeyOn` detecta bits de botões recém-pressionados (estado atual AND NOT estado anterior). Os scripts do Hades Workshop forneceram as regras de fase, as transições de pontuação e a janela de autorização. Uma nova inspeção do assembly gerenciado original estabeleceu a seguinte configuração de relógio diretamente a partir do IL:

  | Método / token de metadados | Constatação verificada |
  |---|---|
  | `SceneDirector.SetTargetFrameRateForCurrentScene` / `0x060007A5` | O ramo de cenas de field solicita `Application.targetFrameRate = 30` (IL_0070–0072). |
  | `HonoBehaviorSystem..cctor` / `0x06000ACA` | Inicializa `TargetFrameTime` com o valor de precisão simples 0,03333333507180214 s, ou seja, nominalmente 1/30 s. |
  | `FieldMap.HonoAwake` / `0x06000B34` | Define o mesmo tempo nominal de quadro e desabilita o salto de quadros por padrão (IL_00CE–00E4); os mapas especiais 3009–3011 o habilitam. |
  | `HonoluluFieldMain.HonoUpdate` / `0x06000C05` | Define `frameTime = 1 / (30 * FastForwardFactor)` durante a execução normal de um field; acumula `UnityEngine.Time.deltaTime`, compara com o limiar, subtrai um tempo de quadro e realiza no máximo uma atualização de field por chamada (IL_0001–0018, IL_004C–0090, IL_012E–0144). Não há um laço while para recuperar atualizações atrasadas nesse método. |
  | `HonoluluFieldMain.FF9FieldLocationMain` / `0x06000C06` e `FF9FieldMapMain` / `0x06000C07` | A atualização de field chega ao motor de eventos por `EventEngine.ServiceEvents` (IL_00E9 de FF9FieldMapMain), que executa os scripts de eventos do mapa. |

  A frequência lógica nominal definida no código da versão Steam é de **30 Hz**, equivalente a um tick a cada **33,333333… ms**. Entretanto, como a função de atualização de field executa no máximo um tick lógico por chamada, sua frequência efetiva pode ser limitada pela cadência de atualização do motor Unity. A função usa um `if`, sem um laço `while` para executar ticks adicionais e recuperar o atraso acumulado dentro da mesma chamada.

  Caso as chamadas ocorram a **30000/1001 Hz** (aproximadamente 29,97 Hz), uma a cada **33,366667 ms**, e não existam chamadas adicionais de compensação, a lógica do minijogo acompanhará essa frequência inferior, apesar de sua configuração nominal de 30 Hz. Essa é uma explicação condicional baseada no código da Steam; a cadência interna das chamadas no PS5 não foi medida diretamente.
- **Temporização visual (PS5):** antes da investigação da DLL, versões experimentais com otimizadores já apontavam para um tick lógico de 1001/30000 de segundo. Os registros desses otimizadores documentam um ajuste de **29,969964 Hz**, calculado a partir de 237 eventos selecionados de aparecimento do balão. Esse valor é muito próximo da frequência racional exata 30000/1001 Hz. A medição usa os instantes registrados do vídeo recebido, não uma leitura direta do relógio do PS5.
- **Validação de ponta a ponta:** a tentativa com mais de 2.000 saltos usou a frequência de 30000/1001 Hz. As tentativas com a versão fixa de 30 Hz ficaram abaixo de 300 saltos.

<p align="center">
  <a href="Images/clock-accuracy.svg">
    <img src="Images/clock-accuracy.svg" alt="Comparação da frequência nominal de 30 Hz, do modelo de 30000/1001 Hz e do ajuste relatado de 29,969964 Hz a partir de 237 observações de vídeo" width="100%">
  </a>
  <br>
  <em>Comparação de frequências: a configuração nominal de 30 Hz da Steam, a taxa exata de 30000/1001 Hz do modelo (aproximadamente 29,970029970 Hz) e o ajuste experimental relatado de 29,969964 Hz a partir de 237 eventos selecionados de aparecimento do balão. O eixo de frequência começa em 29,965 Hz para mostrar a proximidade entre os valores.</em>
</p>

O ajuste relatado fica aproximadamente **0,000065970 Hz abaixo** da frequência do modelo. 

A frequência fracionária é **uma taxa de agendamento sustentada pelos testes** nessa configuração. O valor 30000/1001 não foi encontrado como uma constante literal na DLL da Steam; seu uso é respaldado pelas medições e pela tentativa bem-sucedida.

O agendamento de 30 Hz se adianta em relação ao modelo bem-sucedido: cerca de 52,8 ms na pontuação 100, 134,4 ms na pontuação 300, 414 ms no comando que autoriza o salto 1.000 e 814 ms no comando que autoriza o salto 2.000. Essa diferença basta para sair de uma janela válida de entrada.

<p align="center">
  <a href="Images/accumulated-error.svg">
    <img src="Images/accumulated-error.svg" alt="Antecipação prevista do agendamento de 30 Hz em relação ao modelo de 30000/1001 Hz ao longo de 2000 saltos" width="100%">
  </a>
  <br>
  <em>Desvio calculado entre relógios, não variação medida na entrega. Os dois agendamentos compartilham X0 e os mesmos ticks lógicos. O eixo horizontal identifica o salto autorizado (pontuação atual + 1): cerca de 134 ms no salto 300, 414 ms no salto 1.000 e 814 ms no salto 2.000. Isso explica a diferença de indexação em relação à pontuação 300 no texto acima.</em>
</p>

### Agendamento absoluto

Defina o tick zero em X0. O modelo normaliza a fase inicial da corda para 128, com incremento de 8. O cruzamento que contabiliza a pontuação é avaliado antes de avançar a corda em cada tick simulado; isso considera a ordem em que o cruzamento e a autorização são observados pelos field events.

Para uma janela que inclui o primeiro e o último tick válidos:

```text
center_tick = (first_tick + last_tick) / 2
target_ns = round(center_tick * 1,000,000,000 * 1001 / 30000)
local_deadline_ns = origin_ns + target_ns
```

O cálculo usa `Fraction` do Python até a conversão final para nanossegundos inteiros, na frequência racional exata de **30000/1001 Hz**. Aqui, `origin_ns` é a leitura do relógio local imediatamente antes de iniciar o primeiro comando ADB, e não quando o PS5 efetivamente o reconhece. Ela não é armazenada no CSV: `target_ns` é o tempo absoluto determinístico desde X0, não um intervalo a somar após o comando anterior. Mudar o horário de início não altera esse valor de referência.

O arquivo **[reference_windows.csv](reference_windows.csv)** contém **3.000 janelas de autorização consecutivas**, geradas pelo algoritmo determinístico do projeto, com valores de `score` de 1 a 3000. Ele serve como referência matemática para validar implementações em outras linguagens, como **C, C++, Rust e JavaScript**, independentemente do método de envio dos comandos.

X0 inicia o jogo e não tem uma linha no CSV. A coluna `score` é o placar previsto antes do próximo comando; a última linha, `score = 3000`, descreve o comando para autorizar o salto 3001.

| Coluna | Significado |
| --- | --- |
| `score` | Placar previsto do jogo **antes da emissão do próximo comando**. Por exemplo, `score = 1` descreve a janela para autorizar o salto 2. |
| `first_tick` | Primeiro tick lógico permitido da janela de autorização, inclusive, contado a partir de X0. |
| `last_tick` | Último tick lógico permitido da janela de autorização, inclusive, contado a partir de X0. |
| `center_tick` | Ponto médio exato `(first_tick + last_tick) / 2`, que pode ser um tick inteiro ou meio tick. Esse é o alvo do agendamento. |
| `target_ns` | Instante-alvo absoluto **em nanossegundos desde X0**, calculado a partir de `center_tick` na frequência racional exata de **30000/1001 Hz**, com um único arredondamento final para inteiro. |

A tabela abaixo reúne os exemplos de agendamento e a referência CSV. Suas cinco primeiras colunas reproduzem exatamente os valores do arquivo, mantendo o ponto decimal e os números sem separador de milhar. A coluna adicional **Tempo desde X0 (ms)** converte `target_ns` para milissegundos, arredondados a três casas decimais para facilitar a leitura; ela não é um campo do CSV. Os exemplos abrangem as primeiras janelas, as transições de velocidade, a seção alternada e a faixa posterior de velocidade constante.

| `score` | `first_tick` | `last_tick` | `center_tick` | `target_ns` | Tempo desde X0 (ms) |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 23 | 32 | 27.5 | 917583333 | 917,583 |
| 2 | 43 | 52 | 47.5 | 1584916667 | 1.584,917 |
| 19 | 383 | 392 | 387.5 | 12929583333 | 12.929,583 |
| 20 | 402 | 409 | 405.5 | 13530183333 | 13.530,183 |
| 50 | 881 | 887 | 884 | 29496133333 | 29.496,133 |
| 100 | 1580 | 1586 | 1583 | 52819433333 | 52.819,433 |
| 200 | 2880 | 2884 | 2882 | 96162733333 | 96.162,733 |
| 201 | 2890 | 2896 | 2893 | 96529766667 | 96.529,767 |
| 300 | 4029 | 4034 | 4031.5 | 134517716667 | 134.517,717 |
| 301 | 4041 | 4046 | 4043.5 | 134918116667 | 134.918,117 |
| 999 | 12417 | 12422 | 12419.5 | 414397316667 | 414.397,317 |
| 3000 | 36429 | 36434 | 36431.5 | 1215597716667 | 1.215.597,717 |

O modelo prevê que o salto 1.000 seja contabilizado no tick 12.425, aproximadamente 414,581 segundos após X0.

A decisão central é calcular o instante de cada comando a partir da mesma origem. Se um comando atrasar 5 ms, esse atraso não será somado ao instante do próximo.

O cálculo não acumula erros de arredondamento: o erro matemático é de no máximo meio nanossegundo por instante absoluto. Isso não significa que a execução tenha essa precisão. O agendamento real, a criação do processo ADB, a injeção de entrada no Android e a entrega pela rede **não** têm precisão de nanossegundos.

A lógica do jogo não depende de uma correção visual a cada salto, e o programa continua gerando janelas futuras depois de 1.000. A velocidade final permanece constante no modelo.

#### Golden Master Testing

Na metodologia **[Golden Master Testing](https://www.codurance.com/publications/2012/11/11/testing-legacy-code-with-golden-master)**, o CSV é a saída de referência com a qual se comparam os resultados de uma nova implementação. Desde que o modelo e suas condições iniciais sejam preservados, **os valores de referência serão numericamente idênticos em todas as execuções**. Uma reprodução exata coincide nos cinco campos das 3.000 linhas; uma implementação com menor resolução temporal pode usar a tolerância prática abaixo.

Para validar uma implementação em outra linguagem, inicialize-a com o mesmo estado de `command_windows()` e gere as 3.000 janelas sem enviar comandos. Compare-as linha a linha com estes critérios:

- **Estrutura das janelas:** as pontuações, `first_tick`, `last_tick` e `center_tick` devem coincidir. Uma diferença apenas de formatação decimal, como `884` em vez de `884.0`, não altera o valor numérico.
- **Instante-alvo calculado:** para compatibilidade prática, aceite uma diferença absoluta de **no máximo 2 ms (2.000.000 ns) em `target_ns` para cada comando**. Esse limite vale por linha, não para a média da sequência. Para reprodução matemática exata, a diferença continua sendo zero.

Mantenha a frequência racional de **30000/1001 Hz** e calcule cada alvo a partir de X0, arredondando apenas o tempo final para a precisão necessária à nova implementação. A aritmética exata com inteiros/racionais e o arredondamento de `ns()` reproduzem a referência; unidades de tempo menos precisas podem introduzir pequenas diferenças. O agendamento absoluto evita propagar o erro de temporização de um comando para o seguinte, mas não elimina o desvio causado por uma frequência incorreta ou pela soma de intervalos arredondados.

Nessas 3.000 janelas, a menor distância do centro até um dos extremos permitidos é de **66,733… ms**; a distância correspondente entre os extremos é de **133,466… ms**. Uma diferença de 2 ms no alvo calculado consome apenas uma pequena parte dessa margem. Essa tolerância se aplica à representação do tempo na nova implementação, não altera o modelo publicado nem constitui uma margem medida para a entrega dos comandos.

**Esse CSV valida a reprodução do modelo matemático**, de forma exata ou dentro da tolerância declarada para os instantes-alvo. Ele não valida a precisão temporal da execução física, a confiabilidade da transmissão dos comandos ao console nem o recebimento efetivo de uma entrada pelo jogo. Passar nessa comparação não constitui um registro experimental de 3.000 saltos bem-sucedidos.

## Comparação com Septomor e QueueTip

O [FF9 Jump Rope Script original](https://github.com/septomor/FF9-Jump-Rope-Script) foi criado por **Septomor** e depois incorporou a implementação de **QueueTip**. Ambas podem ser encontradas em [Jump.ahk](https://github.com/septomor/FF9-Jump-Rope-Script/blob/master/Jump.ahk), nas rotinas `SeptS` e `QueueTipS`.

Inicialmente, tentei essas soluções da comunidade sem sucesso. Nos testes com Chiaki, a causa mais provável das falhas foi o envio dos comandos ao console. O aplicativo oficial para PC apresentou outro problema: não reconhecia as entradas geradas por software.

Os scripts anteriores aproximam o ritmo com intervalos inteiros em milissegundos, usam uma latência inicial ajustável e compartilham uma rotina de compensação para corrigir desvios de temporização medidos. QueueTip usa uma mudança de pixel para a sincronização inicial; Septomor usa uma espera inicial fixa. Ambos também usam detecção visual de falhas para reinicio das tentativas.

A presença de constantes de intervalo e ajustes de temporização sugere uma possível origem empírica, mas **essa é uma inferência da leitura do código, não uma confirmação do método de desenvolvimento**. Não sabemos se Septomor e QueueTip chegaram a esses valores por medições, dedução, tentativa e erro ou uma combinação de métodos. O código permite descrever como os scripts funcionam, mas não estabelece como seus autores os desenvolveram.

O novo algoritmo calcula cada comando a partir das regras extraídas de fase e autorização.

| Característica | Septomor / QueueTip (implementação original combinada) | Esta implementação |
| --- | --- | --- |
| Cálculo da temporização | Constantes de intervalo definidas no código; origem dos valores não confirmada | Simulação de fase derivada dos scripts de field |
| Intervalos regulares | 667, 532, 467, 433, 383, 400/401 ms | Ticks lógicos exatos convertidos a 30000/1001 Hz |
| Seção alternada | Média de 383 ms, mais uma correção pontual | Fases alternadas e centros de janelas modelados explicitamente |
| Transições de velocidade | Alteração do intervalo em contagens específicas | Simulação da mudança de fase e cálculo da nova janela |
| Correção de erros | Compensação pelo tempo decorrido, reiniciada em transições selecionadas | Instantes-alvo absolutos relativos a X0 |
| Sincronização visual | Atraso inicial fixo (Septomor) ou detecção inicial de pixel (QueueTip) | Sem sincronização automática baseada em imagens |
| Recuperação | Detecção visual de falhas e reinício | Parada e reinício manuais |
| Transporte de entrada | AutoHotkey / Remote Play no PC | ADB / Remote Play oficial no Android |

### Comparação dos instantes de pressionamento

A tabela compara o início de cada pressionamento nos mesmos marcos da tabela de janelas. A pontuação prevista é a do nosso modelo antes do próximo comando: a linha 999 corresponde ao comando que autoriza o salto 1.000.

**Tempos nominais em milissegundos desde X0, usando `latency = 710` em Septomor e QueueTip.** Na coluna QueueTip, **D** é o tempo desde X0 até a detecção da mudança de pixel; esse instante depende do vídeo recebido e não é determinado pela variável `latency`.

| Pontuação prevista | Septomor (ms) | QueueTip (ms) | Nosso modelo (ms) | Delta Septomor − modelo (ms) |
| ---: | ---: | ---: | ---: | ---: |
| 1 | 810,000 | D + 490,000 | 917,583 | −107,583 |
| 2 | 1.477,000 | D + 1.157,000 | 1.584,917 | −107,917 |
| 19 | 12.816,000 | D + 12.496,000 | 12.929,583 | −113,583 |
| 20 | 13.483,000 | D + 13.163,000 | 13.530,183 | −47,183 |
| 50 | 29.443,000 | D + 29.123,000 | 29.496,133 | −53,133 |
| 100 | 52.793,000 | D + 52.473,000 | 52.819,433 | −26,433 |
| 200 | 96.093,000 | D + 95.773,000 | 96.162,733 | −69,733 |
| 201 | 96.476,000 | D + 96.156,000 | 96.529,767 | −53,767 |
| 300 | 134.413,000 | D + 134.093,000 | 134.517,717 | −104,717 |
| 999 | 414.213,000 | D + 413.893,000 | 414.397,317 | −184,317 |

O delta usa Septomor menos o nosso modelo: valores negativos indicam pressionamentos antecipados em relação ao centro da janela; positivos indicam atrasos. Ele é calculado antes do arredondamento dos tempos exibidos.

Septomor e QueueTip compartilham a rotina `timings` no [código comparado](https://github.com/septomor/FF9-Jump-Rope-Script/blob/master/Jump.ahk), mas têm referências iniciais diferentes. A simulação inclui as mudanças de intervalo, a correção de 20 ms em `i = 260` e os trechos de 401 ms, com execução ideal e sem atrasos extras. Os valores são arredondados apenas para exibição.

No comando final para 1.000 saltos, Septomor fica aproximadamente **184,317 ms adiantado** em relação ao centro previsto pelo modelo. Para QueueTip, a diferença é **D − 504,317 ms**; sem medir D, não há um valor absoluto único. Os tempos são projeções nominais da sequência, não uma afirmação de que cada tentativa chegaria à pontuação indicada.

A diferença varia nas transições de velocidade, pois os algoritmos antigos usam constantes de intervalo em vez de calcular os centros exatos das janelas do nosso modelo. Essa comparação não inclui a resolução real do temporizador do Windows, a latência de transporte, os erros de execução local nem os ajustes do usuário. Portanto, não representa uma taxa de erro medida dos scripts antigos.

Em particular, a abordagem mais recente é mais precisa **matematicamente**, e não simplesmente por usar Python em vez de AutoHotkey. Outra linguagem com um relógio monotônico de alta resolução e instantes-alvo absolutos poderia implementar o mesmo modelo. O trabalho dos autores foi uma referência importante e demonstrou, anos atrás, que a automação determinística era viável.

### Por que os ajustes de `latency` funcionavam?

Os relatos da comunidade mostram uma busca por tentativa e erro para alinhar os scripts ao jogo. Esses relatos descrevem ajustes feitos por quem usou os scripts, não o processo de desenvolvimento dos autores. Alguns exemplos:

| Relato | Ajuste de `latency` e resultado |
| --- | --- |
| [Discussão da comunidade](https://www.playstationtrophies.org/forum/topic/293235-working-on-hail-to-the-king-script-version-for-ps4) | Um relato de 28 de setembro de 2017 descreve 1.020 saltos após reduzir `latency` para 835 ms, depois de várias tentativas com uma versão histórica do script de Septomor. |
| [Guia de configuração para PS4 e PS5](https://fuzzfinger.com/ff9-jump-rope-script-1000-jumps-ps4-ps5/) | Redução do padrão de 710 para 630 ms, com sucesso usando a opção Septomor. |
| [Discussão da comunidade](https://www.playstationtrophies.org/forum/topic/293235-working-on-hail-to-the-king-script-version-for-ps4) | Após testar vários valores, uma tentativa com 840 ms passou de 200 saltos; o objetivo foi alcançado em até mais três tentativas com 838 ms. |
| [Discussão da comunidade](https://www.playstationtrophies.org/forum/topic/293235-working-on-hail-to-the-king-script-version-for-ps4) | Um relato descreve o uso de 822 ms com pouca utilização da rede e 842 ms com utilização maior. |

Esses números são configurações relatadas, não recomendações universais nem medições controladas de latência. No [código original](https://github.com/septomor/FF9-Jump-Rope-Script/blob/master/Jump.ahk), `latency` é uma espera programada: Septomor a aplica após soltar X0 e antes do próximo pressionamento; QueueTip espera `latency - 220` após detectar uma mudança de pixel. No Septomor, o intervalo nominal entre o início de X0 e o próximo pressionamento é `100 + latency` ms. Não é uma medição da internet nem o tempo até o primeiro salto visível: X0 já inicia o minijogo.

O nome da variável favorece uma interpretação ambígua. Há orientações da comunidade que a associam à qualidade da conexão, como o [guia que recomenda reduzir 710 para 640 ou 630](https://fuzzfinger.com/ff9-jump-rope-script-1000-jumps-ps4-ps5/). Isso mostra uma associação entre a configuração e a rede. A rede pode influenciar a entrega dos comandos; o valor digitado em `latency`, porém, controla uma pausa local, não mede o ping nem corrige automaticamente a conexão.

**A imprecisão está no alinhamento e na aproximação dos tempos, não nas regras do minijogo.** A partir do primeiro comando aceito no estado inicial correto, a lógica extraída é totalmente determinística: enquanto os saltos forem autorizados, a fase, as mudanças de velocidade e as janelas de autorização seguem a mesma sequência de ticks. O que pode variar é a execução no PC e a entrega dos comandos ao console.

O modelo explica por que vários ajustes podiam funcionar: **o comando precisava chegar dentro da janela de permissão, não exatamente no centro dela**. Para cada comando, a condição lógica é:

```text
first_tick[n] <= observed_tick[n] <= last_tick[n]
```

Aqui, `observed_tick[n]` é o tick em que o jogo reconhece o comando, e os extremos são os ticks válidos calculados por `command_windows()`. A condição pressupõe uma tentativa ainda válida e um novo evento de botão, como descrito nas regras de autorização.

Por exemplo, na pontuação 200, o modelo permite os ticks **2880 a 2884**, com centro em **2882**. Um comando reconhecido no tick 2881 ou 2883 também é válido: ele está cerca de **33,367 ms** antes ou depois do centro. A distância do centro a cada extremo é de **66,733 ms**. São posições na escala lógica do modelo; não uma garantia de tolerância equivalente na chamada local ao ADB ou ao Remote Play.

#### Deltas de Septomor com os valores discutidos pela comunidade

**Somente a variável `latency` do Septomor muda nesta comparação. O nosso modelo permanece fixo**, mirando os centros calculados a 30000/1001 Hz. Usamos o mesmo código e os mesmos intervalos da tabela anterior. Os valores 630, 822, 838, 840 e 842 vêm dos relatos citados; 710 é o padrão. Aplicá-los aqui ao Septomor é uma simulação comparativa, não uma reprodução dos ambientes ou das variantes de script de cada relato.

A primeira linha mostra a distância do centro ao primeiro e ao último tick válido. As demais mostram o delta em relação ao nosso modelo, em ms: negativo significa antecipação; positivo, atraso. O delta zero do nosso modelo indica que ele mira o próprio centro calculado, não que a entrega física tenha erro zero. Valores em **negrito** ultrapassam os extremos de ticks usados nesta comparação nominal.

| Referência / `latency` do Septomor | Pontuação 1 | Pontuação 100 | Pontuação 200 | Pontuação 300 | Pontuação 999 |
| --- | ---: | ---: | ---: | ---: | ---: |
| Margem do centro aos extremos (ms) | ±150,150 | ±100,100 | ±66,733 | ±83,417 | ±83,417 |
| Delta do nosso modelo (ms) | 0,000 | 0,000 | 0,000 | 0,000 | 0,000 |
| 630 ms | **−187,583** | **−106,433** | **−149,733** | **−184,717** | **−264,317** |
| 710 ms (padrão) | −107,583 | −26,433 | **−69,733** | **−104,717** | **−184,317** |
| 822 ms | +4,417 | +85,567 | +42,267 | +7,283 | −72,317 |
| 838 ms | +20,417 | **+101,567** | +58,267 | +23,283 | −56,317 |
| 840 ms | +22,417 | **+103,567** | +60,267 | +25,283 | −54,317 |
| 842 ms | +24,417 | **+105,567** | +62,267 | +27,283 | −52,317 |

Na pontuação 200, o delta de **−69,733 ms** com `710` já fica **3,000 ms antes** do primeiro tick válido, cuja distância ao centro é 66,733 ms. Na pontuação 300, a antecipação ultrapassa esse extremo em **21,300 ms**; na 999, em **100,900 ms**. Portanto, o padrão não apenas se aproxima dos limites: nesta projeção ideal, chega a ultrapassá-los. São instantes na escala lógica do modelo; o reconhecimento real depende da amostragem dos botões e da entrega. A tabela projeta a sequência mesmo após um possível erro e não verifica todos os saltos entre os marcos.

**Reduzir `latency` no Septomor antecipa os comandos; aumentar atrasa.** Quando um comando está perto da borda tardia, uma pequena redução pode colocá-lo mais para dentro. Por exemplo, reduzir de 840 para 838 melhora em 2 ms a margem contra atraso na pontuação 200: de aproximadamente 6,467 para 8,467 ms. Isso é compatível com a melhora relatada, mas não prova sua causa nem garante que toda a sequência caiba nas janelas.

Já reduzir o Septomor de **710 para 630** antecipa tudo em mais 80 ms e piora os deltas negativos desta simulação. **O sucesso relatado com 630 não é explicado apenas por essa redução sob as mesmas hipóteses do nosso modelo.** Seria necessário medir as diferenças de execução, referência inicial, reconhecimento dos botões ou variante usada naquele ambiente. Um atraso constante comum a todos os comandos não resolve essa diferença, pois se cancela em relação a X0. Os relatos não contêm essas medições, portanto não podemos determinar a causa exata.

O que o modelo demonstra é que ajustes podem deslocar comandos para dentro ou para fora das janelas, conforme o lado em que eles já estavam. Mais de um valor pode funcionar se **todos** os comandos forem reconhecidos em ticks permitidos. Isso explica a possibilidade de sucesso com ajustes distintos, sem transformar uma redução de `latency` em regra universal.

O ajuste inicial também podia compensar parcialmente o desvio dos intervalos aproximados ao longo de uma tentativa finita. Porém, um deslocamento fixo não corrige a frequência do relógio, as diferenças entre janelas nas transições de velocidade nem atrasos variáveis de entrega. O nosso modelo calcula cada janela e mira seu centro para maximizar a margem disponível; a execução ainda depende de uma origem bem alinhada e da entrega confiável dos comandos.

#### Faixa nominal de sincronização em todas as janelas

<p align="center">
  <a href="Images/latency-range.svg">
    <img src="Images/latency-range.svg" alt="Intervalo calculado de sincronização do Septomor entre 830,900 e 836,533 ms comparado aos ajustes da comunidade" width="100%">
  </a>
  <br>
  <em>Previsão matemática para os 999 comandos após X0: a interseção dos deslocamentos iniciais permitidos é de 830,900 a 836,533 ms. Os ajustes da comunidade são relatos históricos, não medições controladas em condições idênticas.</em>
</p>

Esse intervalo usa a mesma sequência do Septomor das tabelas, incluindo o pressionamento inicial de 100 ms, e os primeiros e últimos ticks permitidos de `command_windows()`. Para cada pontuação, subtraem-se de ambos os extremos da janela os intervalos decorridos do Septomor e os 100 ms iniciais. O maior limite inferior (pontuação 799) e o menor limite superior (pontuação 100) definem a interseção. Sua largura é de apenas **5,633 ms**; essa é a margem comum para um único ajuste fixo de início, não a largura de uma janela individual de salto.

O ajuste de **835 ms** representado no gráfico fica dentro desse intervalo nominal; **838 ms** fica aproximadamente **1,467 ms** acima dele. O relato de sucesso indicado no SVG está documentado na [Discussão da comunidade](https://www.playstationtrophies.org/forum/topic/293235-working-on-hail-to-the-king-script-version-for-ps4). Um resumo de 29 de setembro de 2017 na mesma discussão também inclui 835 entre os ajustes relatados como bem-sucedidos. São relatos da comunidade, não uma validação controlada do intervalo calculado. Variantes históricas do script, a amostragem dos botões e a entrega podem diferir desta projeção. Portanto, o intervalo não é uma recomendação de substituição de parâmetro nem uma garantia de sucesso.

### Por que priorizar a entrega dos comandos em vez de ajustar `latency`?

As janelas são curtas. No exemplo da pontuação 200, há apenas cerca de 66,733 ms entre o centro e cada extremo modelado. **Mirar diretamente no centro é a escolha que maximiza a margem para antecipações e atrasos.** Com o relógio validado e as janelas calculadas, procurar um valor de `latency` por tentativa e erro é contraproducente: deslocar os comandos para um lado reduz a margem do outro e pode apenas esconder uma entrega inconsistente.

O primeiro comando também fornece a referência temporal para os seguintes. Se todos sofrerem o mesmo atraso de transporte, esse atraso se cancela ao medir os tempos relativos ao primeiro comando aceito pelo jogo. Por exemplo, um atraso constante de 40 ms desloca tanto o início quanto os comandos seguintes em 40 ms, preservando seus intervalos. O que importa é a diferença de atraso entre cada comando e o primeiro.

Pequenas variações são absorvidas pela margem da janela, desde que não a ultrapassem. Isso não é uma correção ativa de latência: o script não mede nem recupera comandos atrasados. Um pico de atraso, um comando perdido ou um primeiro comando excepcionalmente atrasado ainda pode invalidar a tentativa.

**Se a configuração publicada falhar na primeira tentativa, a prioridade é verificar o estado inicial e aumentar a confiabilidade do envio dos comandos, mantendo os parâmetros de temporização.** Confira as coordenadas, o reconhecimento do botão, a conexão USB, a estabilidade da rede e a carga do PC e do Android. Uma falha isolada não justifica alterar a frequência de 30000/1001 Hz, a duração de 133 ms ou os instantes calculados. Só reavalie o modelo se medições reproduzíveis apontarem uma diferença de comportamento na versão do jogo.

## Adaptação do algoritmo para outro método de entrada

O modelo central é deliberadamente independente do Android. Se surgir um novo cliente de Remote Play, um dispositivo de macros de controle compatível ou outro mecanismo confiável de entrada, siga estas diretrizes:

1. **Construa o modelo determinístico.** Acompanhe a fase inteira atual e anterior da corda, a pontuação, o incremento de velocidade e o modo de velocidade alternada. Inicialize o modelo na primeira entrada aceita do botão X.
2. **Gere janelas de entrada.** Siga as regras de reinício de fase, cruzamento de pontuação e autorização. Para cada pontuação, produza o intervalo inclusivo de ticks válidos. Inclua as mudanças de velocidade e a seção alternada, não apenas os intervalos nominais.
3. **Calcule instantes-alvo absolutos.** Converta o ponto médio de cada janela usando o modelo exato de 30000/1001 Hz e um relógio monotônico de alta resolução. Nunca some atrasos arredondados individualmente.
4. **Escolha um mecanismo confiável de entrada.** Ele deve emitir um pressionamento e uma liberação distintos por janela. O toque parado de 133 ms é específico do caminho Android testado com sucesso; outro transporte de controle pode precisar de uma duração diferente.
5. **Alinhe a origem.** Use o primeiro comando aceito pelo jogo como referência e mantenha o mesmo caminho de envio para os seguintes. Um atraso de transporte comum a todos os comandos se cancela nos tempos relativos; variações consomem a margem das janelas. Ao implementar um novo método de entrada, meça qualquer diferença sistemática entre o primeiro comando e os seguintes antes de considerar uma correção de origem.
6. **Meça a execução, não apenas os cálculos.** Registre os instantes-alvo agendados, os instantes reais de envio local, a conclusão das mensagens e os erros. Um retorno bem-sucedido da API não confirma que o console recebeu ou que o jogo aceitou a entrada.

No arquivo Python, o modelo e o agendamento estão separados do envio dos comandos:

| Função | Responsabilidade |
| --- | --- |
| `command_windows()` | Gerar as janelas lógicas de entrada |
| `ns()` | Converter ticks em nanossegundos com precisão exata até o arredondamento final |
| `wait_until_ns()` | Aguardar o instante absoluto de cada comando |
| `adb_base()` e `send_touch()` | Preparar e enviar os comandos pelo Android |

Para usar outro método de entrada, substitua as funções específicas do Android e mantenha um agendador equivalente, com uma medição adequada da origem em `run_attempt()`.

Antes de testar o envio dos comandos, valide a implementação com as 3.000 janelas documentadas em [agendamento absoluto e referência CSV](#agendamento-absoluto), usando Golden Master Testing.

O modelo representa tanto as regras de cada salto quanto a diferença sistemática entre o relógio nominal de 30 Hz e a frequência efetiva observada nos testes. Ele usa **exatamente 30000/1001 Hz**, aproximadamente **29,97002997 Hz**, para converter os ticks em tempo. Essa diferença não é uma oscilação aleatória que o script tenta adivinhar: é uma cadência fracionária incorporada ao cálculo. A implementação interna do relógio no PS5 não foi medida diretamente, mas essa taxa de agendamento foi sustentada pelos testes.

A precisão do agendamento foi suficiente para executar **mais de 2.000 saltos consecutivos**, mesmo enviando os comandos por ADB e pelo Remote Play oficial no smartphone. O resultado valida a combinação do modelo e do meio de envio naquela tentativa; a confiabilidade da entrega continua sendo necessária em cada execução.

Se houver, agora ou no futuro, um meio ainda mais confiável de enviar os comandos ao console, **a mesma lógica matemática pode ser transportada para ele**. Basta adaptar a camada de envio, preservar os instantes absolutos e verificar a referência do primeiro comando. Não é necessário redescobrir o ritmo do minijogo nem procurar novos intervalos por tentativa e erro.

### O que significa `local deadline outside the predicted window`?

```text
END | local deadline outside the predicted window | 560 ADB commands returned
```

Essa mensagem significa que **o próprio script interrompeu a tentativa porque perdeu o prazo local de envio do próximo comando**. Ela não é uma detecção visual de que Vivi tropeçou. O número 560 conta os comandos ADB que retornaram sem erro detectado, incluindo X0; não confirma 560 saltos nem o recebimento de todos esses comandos pelo jogo.

Em `run_attempt()`, o script mira o centro de cada janela e estabelece um limite de segurança meio tick antes do último tick válido:

```python
target = origin + ns(w.center)
latest = origin + ns(w.last - Fraction(1, 2))
```

Depois de aguardar o instante programado, ele consulta `time.perf_counter_ns()`. Se o relógio local já ultrapassou `latest`, encerra a tentativa **antes de enviar o próximo X**. Essa proteção evita enviar deliberadamente um comando fora do prazo local previsto; ela não mede o instante em que o console o receberia.

Na faixa a partir de 300 saltos, as janelas têm seis ticks elegíveis. O centro fica 2,5 ticks antes do último, e o limite de segurança retira mais meio tick. Assim, o script permite aproximadamente **66,73 ms de atraso local** em relação ao instante programado: dois ticks de 1001/30000 de segundo. Esse é o limite de envio do script, não toda a margem de aceitação do jogo.

Possíveis causas dessa interrupção:

- Um comando ADB anterior demorou excepcionalmente para retornar, impedindo o script de preparar o próximo envio a tempo.
- O Windows atrasou a execução do processo Python.
- Houve uma demora momentânea na comunicação USB com o smartphone.
- Um processo em segundo plano interferiu no agendamento.

A mensagem, sozinha, não identifica qual dessas causas ocorreu. Verifique a carga do PC e do smartphone, a conexão USB e a regularidade dos retornos do ADB. Depois, retorne manualmente ao estado inicial do minijogo e tente novamente, mantendo os parâmetros de temporização. Aumentar o prazo ou deslocar os saltos não torna a entrega mais confiável.

## Limitações e solução de problemas

- **O programa não vê o seu jogo.** Sua pontuação interna prevista só é válida enquanto todos os saltos anteriores tiverem sido bem-sucedidos. A pontuação do console é a referência definitiva.
- **Um comando local atrasado não é reenviado.** Se o prazo de segurança previsto pelo modelo já tiver passado, o script interrompe a tentativa. Mesmo uma chamada local bem-sucedida pode chegar atrasada ao console.
- **Uma falha não pede ajustes de parâmetros.** Mantenha os parâmetros publicados e investigue primeiro o estado inicial e a confiabilidade da entrega dos comandos. O modelo já mira o centro de cada janela; deslocar a sequência por tentativa e erro reduz a margem disponível de um dos lados.
- Se o botão virtual X não responder, verifique as coordenadas, a autorização do ADB, a orientação da tela e se o PS Remote Play oficial está em primeiro plano.
- Se o ADB informar que não há dispositivo conectado, confira o cabo USB, a autorização e os drivers.
- Se os comandos ficarem inconsistentes, reduza a carga desnecessária no PC e no Android e verifique a rede. Teste algumas entradas isoladas antes de atribuir o problema ao modelo de temporização.

Após o uso, desconecte o Remote Play e revogue ou desative a depuração USB caso não precise mais dela.

## Agradecimentos e referências

**Um agradecimento especial a Tirlititi, desenvolvedor do Hades Workshop.** A possibilidade de examinar a lógica real dos field events do FFIX foi o ponto de virada de toda a investigação. Sem essa ferramenta, o projeto provavelmente teria permanecido um exercício de tentativa e erro.

Agradeço também a **Septomor e QueueTip** por seus scripts pioneiros de pular corda e aos membros da comunidade que compartilharam seus experimentos de temporização. Sua abordagem forneceu inspiração e uma referência valiosa para conferir o modelo extraído dos dados do jogo.

- [Hades Workshop — repositório de código de Tirlititi](https://github.com/Tirlititi/Hades-Workshop)
- [Hades Workshop — discussão no Qhimm e informações da ferramenta](https://forums.qhimm.com/index.php?topic=14315.0)
- [Septomor / QueueTip — FF9 Jump Rope Script original](https://github.com/septomor/FF9-Jump-Rope-Script)
- [Implementações originais em AutoHotkey no Jump.ahk](https://github.com/septomor/FF9-Jump-Rope-Script/blob/master/Jump.ahk)
- [Chiaki-ng](https://github.com/chiaki-ng/chiaki-ng)
- [Interfaces Python do chiaki-lib](https://github.com/Rothen/chiaki-lib)
- [PS Remote Play oficial em dispositivos móveis](https://www.playstation.com/en-us/support/games/playstation-remote-play-on-mobile-devices/)
- [Documentação do Android Debug Bridge](https://developer.android.com/tools/adb)
- [Android SDK Platform Tools](https://developer.android.com/tools/releases/platform-tools)

Este é um projeto de automação independente e não oficial, para uso pessoal com uma cópia do jogo obtida legalmente. FINAL FANTASY IX e os nomes relacionados pertencem aos seus respectivos proprietários. Não há vínculo nem endosso implícito da Square Enix, da Sony ou dos desenvolvedores de código aberto citados acima.
