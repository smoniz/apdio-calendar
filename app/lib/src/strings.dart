import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import 'models.dart';

/// User-interface text in Portuguese (Portugal) and English.
class S {
  const S(this.lang);

  final String lang;

  static S of(BuildContext context) =>
      S(Localizations.localeOf(context).languageCode == 'en' ? 'en' : 'pt');

  String _t(String pt, String en) => lang == 'en' ? en : pt;

  String get appName => _t('Calendário APDIO', 'APDIO Calendar');
  String get agenda => _t('Agenda', 'Agenda');
  String get month => _t('Mês', 'Month');
  String get favourites => _t('Favoritos', 'Favourites');
  String get settings => _t('Definições', 'Settings');
  String get search => _t('Pesquisar eventos', 'Search events');
  String get filters => _t('Filtros', 'Filters');
  String get clear => _t('Limpar', 'Clear');
  String get apply => _t('Aplicar', 'Apply');
  String get featured => _t('Em destaque', 'Featured');
  String get upcoming => _t('Próximos eventos', 'Upcoming events');
  String past(int count) => _t('Eventos passados ($count)', 'Past events ($count)');
  String get noEvents => _t('Nenhum evento encontrado.', 'No events found.');
  String get noFavourites => _t(
    'Ainda não guardou eventos. Toque na estrela de um evento para o guardar.',
    'No saved events yet. Tap the star on an event to save it.',
  );
  String get offline => _t(
    'Sem ligação. A mostrar os últimos dados guardados.',
    'Offline. Showing the last saved data.',
  );
  String get rejected => _t(
    'A atualização foi recusada por segurança. A mostrar os últimos dados verificados.',
    'The update was refused for security reasons. Showing the last verified data.',
  );
  String get loadFailed => _t(
    'Não foi possível carregar os eventos. Verifique a ligação e tente de novo.',
    'Could not load events. Check your connection and try again.',
  );
  String get retry => _t('Tentar de novo', 'Try again');
  String get notConfigured => _t(
    'Esta compilação não tem o endereço e a chave do calendário configurados.',
    'This build has no calendar address and key configured.',
  );
  String get cancelled => _t('Cancelado', 'Cancelled');
  String get postponed => _t('Adiado', 'Postponed');
  String get online => _t('Online', 'Online');
  String get organiser => _t('Organização', 'Organiser');
  String get importantDates => _t('Datas importantes', 'Important dates');
  String get prices => _t('Preços', 'Prices');
  String get free => _t('Gratuito', 'Free');
  String get member => _t('Sócio', 'Member');
  String get nonMember => _t('Não sócio', 'Non-member');
  String get student => _t('Estudante', 'Student');
  String get register => _t('Inscrição', 'Register');
  String get website => _t('Página do evento', 'Event website');
  String get joinOnline => _t('Aceder online', 'Join online');
  String get addToCalendar => _t('Adicionar ao calendário', 'Add to calendar');
  String get directions => _t('Ver no mapa', 'Open in maps');
  String get share => _t('Partilhar', 'Share');
  String get save => _t('Guardar', 'Save');
  String get saved => _t('Guardado', 'Saved');
  String get language => _t('Idioma', 'Language');
  String get reminders => _t('Lembretes', 'Reminders');
  String get remindersHint =>
      _t('Para eventos guardados e os seus prazos.', 'For saved events and their deadlines.');
  String get remindersPhoneOnly => _t(
    'Só na aplicação para telemóvel. A versão no navegador não envia lembretes.',
    'Only in the phone app. The browser version sends no reminders.',
  );
  String get remindersOff => _t('Desligados', 'Off');
  String reminderOffset(Duration offset) => switch (offset.inHours) {
    1 => _t('1 hora antes', '1 hour before'),
    24 => _t('1 dia antes', '1 day before'),
    _ => _t('1 semana antes', '1 week before'),
  };
  String get systemLanguage => _t('Idioma do dispositivo', 'Device language');
  String get subscribe => _t('Subscrever no meu calendário', 'Subscribe in my calendar');
  String get subscribeHint => _t(
    'Abre o calendário ICS para Google, Outlook ou Apple.',
    'Opens the ICS calendar for Google, Outlook or Apple.',
  );
  String get deleteData => _t('Apagar os meus dados', 'Delete my data');
  String get deleteDataHint => _t(
    'Remove os favoritos, os lembretes e as preferências deste dispositivo.',
    'Removes favourites, reminders and preferences from this device.',
  );
  String get deleteConfirm => _t(
    'Apagar todos os favoritos e preferências deste dispositivo?',
    'Delete all favourites and preferences on this device?',
  );
  String get cancel => _t('Cancelar', 'Cancel');
  String get delete => _t('Apagar', 'Delete');
  String get privacy => _t('Privacidade', 'Privacy');
  String get privacyText => _t(
    'A aplicação não tem contas nem recolhe dados pessoais. Os seus favoritos ficam apenas neste dispositivo.',
    'The app has no accounts and collects no personal data. Your favourites stay on this device only.',
  );
  String get type => _t('Tipo', 'Type');
  String get topic => _t('Tema', 'Topic');
  String get audience => _t('Público', 'Audience');
  String get region => _t('Região', 'Region');
  String get format => _t('Formato', 'Format');
  String get organiserType => _t('Organizador', 'Organiser');
  String get eventLanguage => _t('Língua do evento', 'Event language');
  String get freeOnly => _t('Só eventos gratuitos', 'Free events only');
  String get dates => _t('Datas', 'Dates');
  String get anyDate => _t('Qualquer data', 'Any date');
  String get proposeEvent => _t('Propor evento', 'Propose an event');
  String get noEmailApp =>
      _t('Não foi possível abrir a aplicação de e-mail.', 'Could not open the email app.');
  String get proposalHelp => _t(
    'Envie os dados do evento por e-mail. A APDIO revê a proposta antes de a publicar. '
        'Se "Abrir e-mail" não fizer nada, copie o texto e cole-o numa mensagem para:',
    'Send the event details by email. APDIO reviews the proposal before publishing it. '
        'If "Open email" does nothing, copy the text and paste it into a message to:',
  );
  String get openEmailApp => _t('Abrir e-mail', 'Open email');
  String get copyText => _t('Copiar texto', 'Copy text');
  String get proposalCopied => _t('Texto copiado.', 'Text copied.');
  String get proposalTo => _t('Para', 'To');
  String get proposalSubjectLabel => _t('Assunto', 'Subject');
  String get proposalSubject => _t('Proposta de evento', 'Event proposal');

  /// The message a person fills in to propose an event. Plain lines, so a
  /// moderator can copy them into an event file.
  String get proposalBody => _t(
    'Preencha o que souber e envie. A APDIO revê a proposta antes de a publicar.\n\n'
        'Título: \n'
        'Tipo (congresso, conferência, workshop, seminário, curso, outro): \n'
        'Data e hora de início: \n'
        'Data e hora de fim: \n'
        'Formato (presencial, online, híbrido): \n'
        'Local e cidade: \n'
        'Organizador: \n'
        'Página do evento (https://): \n'
        'Página de inscrição (https://): \n'
        'Língua do evento: \n'
        'Preço: \n'
        'Prazos importantes: \n'
        'Descrição curta: \n\n'
        'O seu nome e contacto: \n',
    'Fill in what you know and send. APDIO reviews the proposal before publishing it.\n\n'
        'Title: \n'
        'Type (congress, conference, workshop, seminar, course, other): \n'
        'Start date and time: \n'
        'End date and time: \n'
        'Format (in person, online, hybrid): \n'
        'Venue and city: \n'
        'Organiser: \n'
        'Event page (https://): \n'
        'Registration page (https://): \n'
        'Event language: \n'
        'Price: \n'
        'Important deadlines: \n'
        'Short description: \n\n'
        'Your name and contact: \n',
  );

  String get linkFailed => _t('Não foi possível abrir a ligação.', 'Could not open the link.');
  String updated(DateTime when) =>
      '${_t('Atualizado em', 'Updated')} ${DateFormat.yMMMd(_locale).add_Hm().format(when.toLocal())}';

  String formatLabel(String format) => switch (format) {
    'in-person' => _t('Presencial', 'In person'),
    'online' => online,
    'hybrid' => _t('Híbrido', 'Hybrid'),
    _ => format,
  };

  String languageLabel(String code) => switch (code) {
    'pt' => _t('Português', 'Portuguese'),
    'en' => _t('Inglês', 'English'),
    _ => code,
  };

  String get _locale => lang == 'en' ? 'en_GB' : 'pt_PT';

  String day(DateTime date) => DateFormat.yMMMd(_locale).format(date);

  String monthTitle(DateTime date) => DateFormat.yMMMM(_locale).format(date);

  List<String> get weekdayInitials => [
    // 2024-01-01 is a Monday.
    for (var i = 1; i <= 7; i++) DateFormat.E(_locale).format(DateTime(2024, 1, i)),
  ];

  String price(double value) => NumberFormat.currency(locale: _locale, symbol: '€').format(value);

  /// "21 – 23 mar 2027", "6 nov 2026, 09:30 – 17:00", shown in the device time zone.
  String when(Event event) {
    final start = event.localStart;
    final end = event.allDay ? event.end : event.end.toLocal();
    final sameDay = start.year == end.year && start.month == end.month && start.day == end.day;
    if (event.allDay) {
      if (sameDay) return day(start);
      final first = start.year == end.year ? DateFormat.MMMd(_locale).format(start) : day(start);
      return '$first – ${day(end)}';
    }
    final time = DateFormat.Hm(_locale);
    if (sameDay) return '${day(start)}, ${time.format(start)} – ${time.format(end)}';
    return '${day(start)}, ${time.format(start)} – ${day(end)}, ${time.format(end)}';
  }
}
