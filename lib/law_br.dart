import 'package:flutter/material.dart';

import 'law.dart';

/// 1.17.0: resumo das regras do Brasil para o transporte de carga: Lei
/// 13.103/2015 (Lei do Motorista), no CTB e na CLT, já com a decisão do STF
/// na ADI 5322 (2023). Aparece quando o país escolhido nos Ajustes é Brasil.
const List<LawTopic> kLawBr = [
  LawTopic('Direção sem parar e pausa', 'CTB, art. 67-C',
      Icons.local_shipping_rounded, [
    'É proibido dirigir mais de 5 horas e meia sem parar.',
    'Na carga são 30 minutos de descanso dentro de cada 6 horas de direção. '
        'Os 30 minutos podem ser divididos, desde que não passe de 5h30 '
        'seguidas ao volante.',
    'No transporte de passageiros são 30 minutos a cada 4 horas. O '
        'TacoGuard usa as regras da carga.',
    'O TacoGuard soma as pausas e só recomeça a contagem das 5h30 com os 30 '
        'minutos completos. É um pouco mais apertado do que a lei, de '
        'propósito.',
  ]),
  LawTopic('Jornada de trabalho', 'CLT, art. 235-C',
      Icons.timelapse_rounded, [
    'A jornada do motorista empregado é de 8 horas, com até 2 horas extras.',
    'Com convenção ou acordo coletivo podem ser até 4 horas extras. O '
        'TacoGuard não considera esse acordo: avisa às 10 horas.',
    'Conta todo o trabalho: direção, martelo, carga e descarga.',
    'Não há limite próprio de horas de direção por dia ou por semana: o que '
        'limita é a jornada.',
    'A jornada semanal normal é de 44 horas; o que passar disso é hora extra '
        '(Constituição, art. 7.º, XIII).',
  ]),
  LawTopic('Espera na carga e descarga', 'CLT, art. 235-C; STF, ADI 5322',
      Icons.hourglass_bottom_rounded, [
    'O tempo parado à espera de carga, descarga ou fiscalização conta como '
        'jornada. Antes de 2023 ficava de fora e era só indenizado; o STF '
        'derrubou essa regra.',
    'No TacoGuard deixe a espera em Martelo ou Carga/Descarga, não em Pausa.',
  ]),
  LawTopic('Refeição', 'CLT, art. 235-C, § 2.º',
      Icons.free_breakfast_rounded, [
    'O motorista empregado tem no mínimo 1 hora para a refeição.',
    'O TacoGuard não controla esta hora: é só um lembrete. Marque-a como '
        'Pausa, e ela já vale também para os 30 minutos.',
  ]),
  LawTopic('Descanso diário', 'CTB, art. 67-C, § 3.º; CLT, art. 235-C, § 3.º',
      Icons.hotel_rounded, [
    'São 11 horas de descanso dentro de cada 24 horas.',
    'Desde a decisão do STF têm de ser seguidas. A divisão em 8 horas + 3 '
        'horas, que ainda aparece no texto antigo da lei, já não vale.',
    'Não existe descanso reduzido de 9 horas, como na Europa.',
    'Para caberem as 11 horas, a jornada tem de acabar no máximo 13 horas '
        'depois de começar. É a amplitude que o TacoGuard mostra.',
  ]),
  LawTopic('Descanso semanal', 'CLT, art. 235-D; STF, ADI 5322',
      Icons.weekend_rounded, [
    'São 24 horas por semana, mais as 11 horas do descanso diário: 35 horas '
        'seguidas.',
    'O STF derrubou a divisão em dois períodos e o acúmulo de descansos '
        'para gozar na volta da viagem.',
    'O TacoGuard mostra até quando começar o próximo, contando 6 dias desde '
        'o fim do último.',
  ]),
  LawTopic('Dois motoristas', 'CLT, art. 235-D, § 5.º; STF, ADI 5322',
      Icons.groups_rounded, [
    'O descanso com o caminhão andando já não vale: o STF derrubou essa '
        'regra. O descanso tem de ser com o veículo parado.',
    'O TacoGuard controla um motorista só.',
  ]),
  LawTopic('Chegar a um lugar seguro', 'CTB, art. 67-C, § 2.º',
      Icons.report_problem_rounded, [
    'Em situação excepcional, justificada e registrada, pode dirigir mais o '
        'tempo necessário para chegar a um lugar com segurança e '
        'atendimento, sem comprometer a segurança da estrada.',
    'Anote o motivo no disco, no diário de bordo ou na papeleta.',
  ]),
  LawTopic('Multa por não descansar', 'CTB, art. 230, XXIII',
      Icons.gavel_rounded, [
    'Passar do tempo de direção ou não fazer o descanso do art. 67-C é '
        'infração média, com multa.',
    'O veículo fica retido até cumprir o descanso.',
    'Se repetir dentro de 12 meses, passa a infração grave.',
  ]),
  LawTopic('Tacógrafo (cronotacógrafo)',
      'CTB, art. 67-E e 230; Resolução Contran 912/2022',
      Icons.speed_rounded, [
    'Na carga é obrigatório para peso bruto total acima de 4.536 kg '
        '(fabricados a partir de 1999) ou capacidade máxima de tração a '
        'partir de 19 toneladas.',
    'O motorista é responsável por controlar e registrar o tempo de direção: '
        'no tacógrafo, no diário de bordo, na papeleta ou ficha, ou em meio '
        'eletrônico do veículo.',
    'Rodar sem o disco ou a fita, com o disco vencido ou sem o registro das '
        'últimas 24 horas dá infração.',
    'O aparelho tem de estar com a verificação do Inmetro em dia.',
  ]),
  LawTopic('Empregado e autônomo', 'CTB, art. 67-C; CLT, art. 235-C',
      Icons.badge_rounded, [
    'Os tempos do CTB (5h30, 30 minutos e 11 horas de descanso) valem para '
        'todo motorista profissional, também o autônomo.',
    'A jornada de 8 horas + 2 extras, a refeição e a espera são regras do '
        'motorista empregado (CLT). Se é autônomo, use o aviso das 10 horas '
        'só como referência.',
  ]),
  LawTopic('O que muda no TacoGuard', 'Ajuda do app',
      Icons.phone_android_rounded, [
    'O anel conta 5h30 e a pausa é de 30 minutos, que pode dividir.',
    'O limite do dia é o do trabalho (condução + martelo + carga), com a '
        'marca das 8 horas e o máximo de 10.',
    'A semana começa na segunda-feira às 00:00, na hora do telefone.',
    'Cada jornada fica com as regras com que foi feita. Para voltar às da '
        'Europa: Ajustes > País das regras.',
  ]),
];
