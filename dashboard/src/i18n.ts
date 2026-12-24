import type { Kind, Status } from './data'
import type { Period } from './dates'

export const LANGUAGES = { en: 'English', es: 'Español', 'pt-BR': 'Português (Brasil)' }
export type Lang = keyof typeof LANGUAGES

/** Words in {braces} are replaced by a link, code or field: see `fill` in ui.tsx. */
type Texts = {
  dateLocale: string
  minuteUnit: string
  language: string
  email: string
  password: string
  signIn: string
  signOut: string
  wrongLogin: string
  loading: string
  notAdmin: string
  notSetUp: string
  loadFailed: (message: string) => string
  overview: string
  manage: string
  period: string
  periods: Record<Period, string>
  previous: Record<Period, string>
  next: Record<Period, string>
  versusPrevious: Record<Period, string>
  goToDate: string
  today: string
  kinds: Record<Kind, string>
  justNow: string
  minutesAgo: (n: number) => string
  hoursAgo: (n: number) => string
  daysAgo: (n: number) => string
  noEmployees: string
  zoneIsUtc: string
  silentMac: (person: string, mac: string, ago: string) => string
  timeByEmployee: string
  activeLabel: (name: string, duration: string) => string
  noDataLabel: (name: string) => string
  noDataPeriod: string
  noDataDay: string
  employee: string
  screenTime: string
  active: string
  mouseMoving: string
  rightNow: string
  rightNowHelp: (minutes: number) => string
  statuses: Record<Status, string>
  latestActivity: string
  lastUpdate: string
  asOf: (app: string, time: string) => string
  lastActive: (ago: string) => string
  notConnected: string
  noMac: string
  explanation: string
  noSuchEmployee: string
  averagePerDay: string
  hoursPerDay: string
  showTable: string
  day: string
  topApps: string
  dayTimeline: (day: string) => string
  chooseDay: string
  time: string
  app: string
  type: string
  duration: string
  failed: (message: string) => string
  tokenFor: (mac: string) => string
  tokenHelp: string
  copy: string
  done: string
  employees: string
  inactive: (name: string) => string
  markInactive: string
  markActive: string
  newEmployee: string
  add: string
  macs: string
  status: string
  version: string
  employeeUsing: (mac: string) => string
  revoked: string
  seen: (ago: string) => string
  newToken: string
  newTokenQuestion: string
  revoke: string
  revokeQuestion: (person: string) => string
  cancel: string
  newMac: string
  macExample: string
  usedBy: string
  addMac: string
  settings: string
  timeZone: string
  interval: string
  save: string
  intervalHelp: string
  appCategories: string
  appCategoriesHelp: string
  categoryOf: (app: string) => string
  websites: string
  websitesHelp: string
  unknownSite: string
  siteNames: string
  siteNamesHelp: string
  siteAddress: string
  siteName: string
  remove: string
  badSite: string
  removeName: (name: string) => string
  seenSites: (n: number) => string
}

const en: Texts = {
  dateLocale: 'en-GB',
  minuteUnit: 'm',
  language: 'Language',
  email: 'Email',
  password: 'Password',
  signIn: 'Sign in',
  signOut: 'Sign out',
  wrongLogin: 'Wrong email or password.',
  loading: 'Loading…',
  notAdmin: 'This account is not an admin, so it cannot see any data.',
  notSetUp: 'Not set up yet: copy {example} to {local}, fill in your Supabase URL and publishable key, and start again.',
  loadFailed: (message) => `Could not load the data: ${message}`,
  overview: 'Overview',
  manage: 'Manage',
  period: 'Period',
  periods: { day: 'Day', week: 'Week' },
  previous: { day: 'Previous day', week: 'Previous week' },
  next: { day: 'Next day', week: 'Next week' },
  versusPrevious: { day: 'vs previous day', week: 'vs previous week' },
  goToDate: 'Go to date',
  today: 'Today',
  kinds: { lightroom: 'Lightroom', photoshop: 'Photoshop', other: 'Other apps', processing: 'Processing', idle: 'Idle' },
  justNow: 'just now',
  minutesAgo: (n) => `${n} min ago`,
  hoursAgo: (n) => `${n} h ago`,
  daysAgo: (n) => `${n} days ago`,
  noEmployees: 'No employees yet. Add the first one under {manage}.',
  zoneIsUtc: 'The studio time zone is still UTC, so days may start at the wrong hour. Set it under {manage}.',
  silentMac: (person, mac, ago) => `${person}’s Mac “${mac}” last reported ${ago}. Missing hours are unknown, not zero.`,
  timeByEmployee: 'Time by employee',
  activeLabel: (name, duration) => `${name}: ${duration} active`,
  noDataLabel: (name) => `${name}: no data`,
  noDataPeriod: 'No data for this period',
  noDataDay: 'No data for this day',
  employee: 'Employee',
  screenTime: 'Screen time',
  active: 'Active',
  mouseMoving: 'Mouse moving',
  rightNow: 'Right now',
  rightNowHelp: (minutes) => `Macs send data every ${minutes} minutes, so this can be about ${minutes + 5} minutes behind, or a little more. Active means someone is using the Mac: calls, meetings and other work away from it do not show.`,
  statuses: { active: 'Active', processing: 'Processing', idle: 'Idle', away: 'No recent activity', silent: 'No contact with the Mac' },
  latestActivity: 'Latest activity',
  lastUpdate: 'Last update',
  asOf: (app, time) => `${app}, as of ${time}`,
  lastActive: (ago) => `Last active ${ago}`,
  notConnected: 'Not connected yet',
  noMac: 'No Mac',
  explanation: 'Active is time in Lightroom, Photoshop and other apps. Processing is an editor working without input, such as an export. Neither processing nor idle counts as active. Screen time is all time with the Mac unlocked and the display on. Mouse moving is extra detail, not a measure of work: keyboard shortcuts and looking at photos do not move the mouse. The comparison uses finished days only, so today is left out.',
  noSuchEmployee: 'This employee does not exist. {overview}',
  averagePerDay: 'Average per recorded day',
  hoursPerDay: 'Hours per day',
  showTable: 'Show as table',
  day: 'Day',
  topApps: 'Top apps, by active time',
  dayTimeline: (day) => `Day timeline: ${day}`,
  chooseDay: 'Choose a day in the chart above.',
  time: 'Time',
  app: 'App',
  type: 'Type',
  duration: 'Duration',
  failed: (message) => `That did not work: ${message}`,
  tokenFor: (mac) => `Token for “${mac}”`,
  tokenHelp: 'Copy it now: it is shown only once. Paste it when {script} asks for it on that Mac.',
  copy: 'Copy',
  done: 'Done',
  employees: 'Employees',
  inactive: (name) => `${name} (inactive)`,
  markInactive: 'Mark inactive',
  markActive: 'Mark active',
  newEmployee: 'New employee',
  add: 'Add',
  macs: 'Macs',
  status: 'Status',
  version: 'Version',
  employeeUsing: (mac) => `Employee using ${mac}`,
  revoked: 'Revoked',
  seen: (ago) => `Seen ${ago}`,
  newToken: 'New token',
  newTokenQuestion: 'The current token stops working.',
  revoke: 'Revoke',
  revokeQuestion: (person) => `Stop accepting data from ${person}’s Mac?`,
  cancel: 'Cancel',
  newMac: 'New Mac',
  macExample: 'iMac 27, desk 2',
  usedBy: 'Used by',
  addMac: 'Add and get token',
  settings: 'Settings',
  timeZone: 'Studio time zone',
  interval: 'Macs send data every {minutes} minutes',
  save: 'Save',
  intervalHelp: 'Each Mac picks up a new interval the next time it sends data.',
  appCategories: 'App categories',
  appCategoriesHelp: 'Apps used in the last 15 days. Changes also apply to past data.',
  categoryOf: (app) => `Category of ${app}`,
  websites: 'Websites, by active time',
  websitesHelp: 'Only the website in front in Chrome and Safari. This time is already included in Other apps.',
  unknownSite: 'Site not identified',
  siteNames: 'Website names',
  siteNamesHelp: 'Give an address a friendly name. It also covers its subdomains, and past data.',
  siteAddress: 'Address',
  siteName: 'Name',
  remove: 'Remove',
  badSite: 'that is not a website address.',
  removeName: (name) => `Remove the name ${name}`,
  seenSites: (n) => `Websites seen in the last 15 days (${n})`,
}

const es: Texts = {
  dateLocale: 'es',
  minuteUnit: 'min',
  language: 'Idioma',
  email: 'Correo electrónico',
  password: 'Contraseña',
  signIn: 'Iniciar sesión',
  signOut: 'Cerrar sesión',
  wrongLogin: 'Correo o contraseña incorrectos.',
  loading: 'Cargando…',
  notAdmin: 'Esta cuenta no es de administrador, así que no puede ver ningún dato.',
  notSetUp: 'Falta la configuración: copia {example} a {local}, escribe la URL y la clave publicable de Supabase y vuelve a iniciar.',
  loadFailed: (message) => `No se pudieron cargar los datos: ${message}`,
  overview: 'Resumen',
  manage: 'Administrar',
  period: 'Período',
  periods: { day: 'Día', week: 'Semana' },
  previous: { day: 'Día anterior', week: 'Semana anterior' },
  next: { day: 'Día siguiente', week: 'Semana siguiente' },
  versusPrevious: { day: 'vs. día anterior', week: 'vs. semana anterior' },
  goToDate: 'Ir a la fecha',
  today: 'Hoy',
  kinds: { lightroom: 'Lightroom', photoshop: 'Photoshop', other: 'Otras apps', processing: 'Procesando', idle: 'Inactivo' },
  justNow: 'ahora mismo',
  minutesAgo: (n) => `hace ${n} min`,
  hoursAgo: (n) => `hace ${n} h`,
  daysAgo: (n) => `hace ${n} días`,
  noEmployees: 'Todavía no hay empleados. Añade el primero en {manage}.',
  zoneIsUtc: 'La zona horaria del estudio sigue siendo UTC, así que los días pueden empezar a una hora incorrecta. Cámbiala en {manage}.',
  silentMac: (person, mac, ago) => `Último envío del Mac “${mac}” de ${person}: ${ago}. Las horas que faltan son desconocidas, no cero.`,
  timeByEmployee: 'Tiempo por empleado',
  activeLabel: (name, duration) => `${name}: ${duration} de actividad`,
  noDataLabel: (name) => `${name}: sin datos`,
  noDataPeriod: 'Sin datos en este período',
  noDataDay: 'Sin datos en este día',
  employee: 'Empleado',
  screenTime: 'Tiempo de pantalla',
  active: 'Activo',
  mouseMoving: 'Ratón en movimiento',
  rightNow: 'Ahora mismo',
  rightNowHelp: (minutes) => `Los Macs envían datos cada ${minutes} minutos, así que esto puede llevar unos ${minutes + 5} minutos de retraso, o algo más. Activo significa que alguien está usando el Mac: las llamadas, las reuniones y otro trabajo lejos de él no aparecen.`,
  statuses: { active: 'Activo', processing: 'Procesando', idle: 'Inactivo', away: 'Sin actividad reciente', silent: 'Sin contacto con el Mac' },
  latestActivity: 'Última actividad',
  lastUpdate: 'Última actualización',
  asOf: (app, time) => `${app}, a las ${time}`,
  lastActive: (ago) => `Última vez activo: ${ago}`,
  notConnected: 'Aún sin conectar',
  noMac: 'Sin Mac',
  explanation: 'Activo es el tiempo en Lightroom, Photoshop y otras apps. Procesando es un editor que trabaja sin intervención, por ejemplo al exportar. Ni procesando ni inactivo cuentan como activo. El tiempo de pantalla es todo el tiempo con el Mac desbloqueado y la pantalla encendida. El ratón en movimiento es un detalle adicional, no una medida del trabajo: los atajos de teclado y mirar fotos no mueven el ratón. La comparación usa solo días terminados, por lo que hoy no se incluye.',
  noSuchEmployee: 'Este empleado no existe. {overview}',
  averagePerDay: 'Media por día registrado',
  hoursPerDay: 'Horas por día',
  showTable: 'Ver como tabla',
  day: 'Día',
  topApps: 'Apps más usadas, por tiempo activo',
  dayTimeline: (day) => `Cronología del día: ${day}`,
  chooseDay: 'Elige un día en el gráfico de arriba.',
  time: 'Hora',
  app: 'App',
  type: 'Tipo',
  duration: 'Duración',
  failed: (message) => `No funcionó: ${message}`,
  tokenFor: (mac) => `Token de “${mac}”`,
  tokenHelp: 'Cópialo ahora: solo se muestra una vez. Pégalo cuando {script} lo pida en ese Mac.',
  copy: 'Copiar',
  done: 'Listo',
  employees: 'Empleados',
  inactive: (name) => `${name} (inactivo)`,
  markInactive: 'Marcar como inactivo',
  markActive: 'Marcar como activo',
  newEmployee: 'Nuevo empleado',
  add: 'Añadir',
  macs: 'Macs',
  status: 'Estado',
  version: 'Versión',
  employeeUsing: (mac) => `Empleado que usa ${mac}`,
  revoked: 'Revocado',
  seen: (ago) => `Conectado ${ago}`,
  newToken: 'Nuevo token',
  newTokenQuestion: 'El token actual dejará de funcionar.',
  revoke: 'Revocar',
  revokeQuestion: (person) => `¿Dejar de aceptar datos del Mac de ${person}?`,
  cancel: 'Cancelar',
  newMac: 'Nuevo Mac',
  macExample: 'iMac 27, mesa 2',
  usedBy: 'Usado por',
  addMac: 'Añadir y obtener token',
  settings: 'Configuración',
  timeZone: 'Zona horaria del estudio',
  interval: 'Los Macs envían datos cada {minutes} minutos',
  save: 'Guardar',
  intervalHelp: 'Cada Mac aplica el nuevo intervalo la próxima vez que envía datos.',
  appCategories: 'Categorías de apps',
  appCategoriesHelp: 'Apps usadas en los últimos 15 días. Los cambios también se aplican a los datos anteriores.',
  categoryOf: (app) => `Categoría de ${app}`,
  websites: 'Sitios web, por tiempo activo',
  websitesHelp: 'Solo el sitio que está al frente en Chrome y Safari. Este tiempo ya está incluido en Otras apps.',
  unknownSite: 'Sitio no identificado',
  siteNames: 'Nombres de sitios web',
  siteNamesHelp: 'Pon un nombre fácil a una dirección. También se aplica a sus subdominios y a los datos anteriores.',
  siteAddress: 'Dirección',
  siteName: 'Nombre',
  remove: 'Quitar',
  badSite: 'eso no es la dirección de un sitio web.',
  removeName: (name) => `Quitar el nombre ${name}`,
  seenSites: (n) => `Sitios vistos en los últimos 15 días (${n})`,
}

const pt: Texts = {
  dateLocale: 'pt-BR',
  minuteUnit: 'min',
  language: 'Idioma',
  email: 'E-mail',
  password: 'Senha',
  signIn: 'Entrar',
  signOut: 'Sair',
  wrongLogin: 'E-mail ou senha incorretos.',
  loading: 'Carregando…',
  notAdmin: 'Esta conta não é de administrador, por isso não pode ver nenhum dado.',
  notSetUp: 'Falta configurar: copie {example} para {local}, preencha a URL e a chave publicável do Supabase e inicie de novo.',
  loadFailed: (message) => `Não foi possível carregar os dados: ${message}`,
  overview: 'Visão geral',
  manage: 'Gerenciar',
  period: 'Período',
  periods: { day: 'Dia', week: 'Semana' },
  previous: { day: 'Dia anterior', week: 'Semana anterior' },
  next: { day: 'Próximo dia', week: 'Próxima semana' },
  versusPrevious: { day: 'vs. dia anterior', week: 'vs. semana anterior' },
  goToDate: 'Ir para a data',
  today: 'Hoje',
  kinds: { lightroom: 'Lightroom', photoshop: 'Photoshop', other: 'Outros apps', processing: 'Processando', idle: 'Inativo' },
  justNow: 'agora mesmo',
  minutesAgo: (n) => `há ${n} min`,
  hoursAgo: (n) => `há ${n} h`,
  daysAgo: (n) => `há ${n} dias`,
  noEmployees: 'Ainda não há funcionários. Adicione o primeiro em {manage}.',
  zoneIsUtc: 'O fuso horário do estúdio ainda é UTC, então os dias podem começar na hora errada. Ajuste em {manage}.',
  silentMac: (person, mac, ago) => `Último envio do Mac “${mac}” de ${person}: ${ago}. As horas que faltam são desconhecidas, não zero.`,
  timeByEmployee: 'Tempo por funcionário',
  activeLabel: (name, duration) => `${name}: ${duration} de atividade`,
  noDataLabel: (name) => `${name}: sem dados`,
  noDataPeriod: 'Sem dados neste período',
  noDataDay: 'Sem dados neste dia',
  employee: 'Funcionário',
  screenTime: 'Tempo de tela',
  active: 'Ativo',
  mouseMoving: 'Mouse em movimento',
  rightNow: 'Agora',
  rightNowHelp: (minutes) => `Os Macs enviam dados a cada ${minutes} minutos, então isto pode estar cerca de ${minutes + 5} minutos atrasado, ou um pouco mais. Ativo significa que alguém está usando o Mac: ligações, reuniões e outros trabalhos longe dele não aparecem.`,
  statuses: { active: 'Ativo', processing: 'Processando', idle: 'Inativo', away: 'Sem atividade recente', silent: 'Sem contato com o Mac' },
  latestActivity: 'Última atividade',
  lastUpdate: 'Última atualização',
  asOf: (app, time) => `${app}, às ${time}`,
  lastActive: (ago) => `Ativo pela última vez ${ago}`,
  notConnected: 'Ainda não conectado',
  noMac: 'Sem Mac',
  explanation: 'Ativo é o tempo no Lightroom, no Photoshop e em outros apps. Processando é um editor trabalhando sem intervenção, como em uma exportação. Nem processando nem inativo contam como ativo. Tempo de tela é todo o tempo com o Mac desbloqueado e a tela ligada. Mouse em movimento é um detalhe extra, não uma medida de trabalho: atalhos de teclado e olhar fotos não movem o mouse. A comparação usa só dias concluídos, por isso hoje fica de fora.',
  noSuchEmployee: 'Este funcionário não existe. {overview}',
  averagePerDay: 'Média por dia registrado',
  hoursPerDay: 'Horas por dia',
  showTable: 'Ver como tabela',
  day: 'Dia',
  topApps: 'Apps mais usados, por tempo ativo',
  dayTimeline: (day) => `Linha do tempo: ${day}`,
  chooseDay: 'Escolha um dia no gráfico acima.',
  time: 'Horário',
  app: 'App',
  type: 'Tipo',
  duration: 'Duração',
  failed: (message) => `Não funcionou: ${message}`,
  tokenFor: (mac) => `Token de “${mac}”`,
  tokenHelp: 'Copie agora: ele só aparece uma vez. Cole quando o {script} pedir nesse Mac.',
  copy: 'Copiar',
  done: 'Pronto',
  employees: 'Funcionários',
  inactive: (name) => `${name} (inativo)`,
  markInactive: 'Marcar como inativo',
  markActive: 'Marcar como ativo',
  newEmployee: 'Novo funcionário',
  add: 'Adicionar',
  macs: 'Macs',
  status: 'Status',
  version: 'Versão',
  employeeUsing: (mac) => `Funcionário que usa ${mac}`,
  revoked: 'Revogado',
  seen: (ago) => `Conectado ${ago}`,
  newToken: 'Novo token',
  newTokenQuestion: 'O token atual deixará de funcionar.',
  revoke: 'Revogar',
  revokeQuestion: (person) => `Parar de aceitar dados do Mac de ${person}?`,
  cancel: 'Cancelar',
  newMac: 'Novo Mac',
  macExample: 'iMac 27, mesa 2',
  usedBy: 'Usado por',
  addMac: 'Adicionar e obter token',
  settings: 'Configurações',
  timeZone: 'Fuso horário do estúdio',
  interval: 'Os Macs enviam dados a cada {minutes} minutos',
  save: 'Salvar',
  intervalHelp: 'Cada Mac aplica o novo intervalo na próxima vez que enviar dados.',
  appCategories: 'Categorias de apps',
  appCategoriesHelp: 'Apps usados nos últimos 15 dias. As mudanças também valem para os dados anteriores.',
  categoryOf: (app) => `Categoria de ${app}`,
  websites: 'Sites, por tempo ativo',
  websitesHelp: 'Só o site que está na frente no Chrome e no Safari. Esse tempo já está incluído em Outros apps.',
  unknownSite: 'Site não identificado',
  siteNames: 'Nomes dos sites',
  siteNamesHelp: 'Dê um nome fácil a um endereço. Ele também vale para os subdomínios e para os dados anteriores.',
  siteAddress: 'Endereço',
  siteName: 'Nome',
  remove: 'Remover',
  badSite: 'isso não é o endereço de um site.',
  removeName: (name) => `Remover o nome ${name}`,
  seenSites: (n) => `Sites vistos nos últimos 15 dias (${n})`,
}

export const dictionaries: Record<Lang, Texts> = { en, es, 'pt-BR': pt }

/** The first supported language in the browser's list; any Portuguese gets pt-BR. */
export function detect(preferred: readonly string[]): Lang {
  for (const tag of preferred) {
    const code = tag.slice(0, 2).toLowerCase()
    if (code === 'pt') return 'pt-BR'
    if (code === 'es' || code === 'en') return code
  }
  return 'en'
}

const KEY = 'ritmo-language'
const listeners = new Set<() => void>()
export let lang: Lang = 'en'
/** The current language's texts. main.tsx redraws the whole page when it changes. */
export let t: Texts = en

function use(next: Lang) {
  lang = next
  t = dictionaries[next]
  if (typeof document !== 'undefined') document.documentElement.lang = next
}

export function setLang(next: Lang) {
  use(next)
  try { localStorage.setItem(KEY, next) } catch { /* storage blocked: the choice lasts until reload */ }
  listeners.forEach((f) => f())
}

export function subscribe(listener: () => void) {
  listeners.add(listener)
  return () => { listeners.delete(listener) }
}

if (typeof document !== 'undefined') {
  let saved: string | null = null
  try { saved = localStorage.getItem(KEY) } catch { /* storage blocked */ }
  use(saved && Object.hasOwn(LANGUAGES, saved) ? (saved as Lang) : detect(navigator.languages))
}
