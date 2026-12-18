import Foundation

/// The languages the interface is available in.
enum Language: String, CaseIterable, Sendable {
    case pt, en

    var displayName: String { self == .pt ? "Português (PT-PT)" : "English" }
    var localeIdentifier: String { self == .pt ? "pt_PT" : "en" }

    /// Portuguese when the system prefers it, English for anything else.
    static func matching(preferred: [String]) -> Language {
        preferred.first?.lowercased().hasPrefix("pt") == true ? .pt : .en
    }
}

/// Every piece of text the app shows, by key.
enum L: String, CaseIterable, Sendable {
    case add, cancel, save, delete, edit, duplicate, back, next
    case on, off, actionAllow, actionBlock, stateAllowed, stateBlocked, statePending, directionOutbound
    case directionInbound, errorSaving, noResultsTitle, noResultsText, filterAll, unsignedWarning, navDashboard, navConnections
    case navRules, navLog, navBlocklists, menuNewRule, menuFind, menuProtection, menuAllowPending, menuBlockPending
    case menuSetupGuide, menuOpen, menuSettings, menuQuit, statusProtected, statusPaused, statusBlockAll, statusDemo
    case heroProtectedText, heroDemoText, heroPausedText, heroBlockAllText, blockAll, blockAllOn, blockAllHelp, blockAllConfirmTitle
    case blockAllConfirmMessage, blockAllConfirmButton, pauseProtection, resumeProtection, pauseHelp, silentMode, silentModeHelp, defaultAction
    case defaultActionHelp, profile, profileHome, profileWork, profilePublic, profileAdd, profileRename, profileDelete
    case profileName, profileNew, demoBadge, demoExplanation, demoBannerTitle, demoEnableFilter, introTagline, introSkip
    case dashDownload, dashUpload, dashAllowedToday, dashBlockedToday, dashDefault, dashTopApps, dashTopHosts, dashRecent
    case dashSeeAll, rankingEmpty, rankingValue, orbitTitle, orbitSubtitle, orbitEmpty, orbitThisMac, orbitNodeHelp
    case orbitNodeHint, chartTraffic, chartTrafficSubtitle, chartRange, chartTime, rangeMinute, rangeHour, rangeDay
    case chartVerdicts, chartVerdictsSubtitle, connectionsSearch, connectionsVerdict, connectionsCount, connectionsArrange, connectionsGroup, connectionsSort
    case groupNone, groupApp, groupHost, sortNewest, sortApp, sortHost, sortData, connectionsPause
    case connectionsResume, connectionsPauseHelp, connectionsClearApp, connectionsEmptyTitle, connectionsEmptyText, flowCreateRule, flowCopyHost, flowShowApp
    case flowAccessibility, inspectorToggle, inspectorEmptyTitle, inspectorEmptyText, inspectorDestination, inspectorHost, inspectorAddress, inspectorPort
    case inspectorProtocol, inspectorDirection, inspectorActivity, inspectorStarted, inspectorDuration, inspectorReceived, inspectorSent, inspectorStatus
    case inspectorOpen, inspectorClosed, inspectorDecision, inspectorReason, inspectorOpenRule, inspectorSignature, inspectorIdentifier, inspectorTeam
    case inspectorPath, reasonRule, reasonBlocklist, reasonBlockAll, reasonDefault, reasonUser, reasonTimeout, reasonPaused
    case reasonSystem, reasonFailOpen, reasonPending, rulesHeader, rulesDefaultLine, rulesNew, rulesSearch, rulesEmptyTitle
    case rulesEmptyText, rulesDropHint, rulesDropNotApp, rulesPriorityTitle, rulesPriorityText, ruleEnabled, ruleEnable, ruleDisable
    case ruleAnyApp, ruleSentenceAllow, ruleSentenceBlock, ruleDestAny, ruleDestAnyOutbound, ruleDestAnyInbound, ruleDestTo, ruleDestFrom
    case ruleSentencePort, ruleSentencePorts, ruleSentenceProtocol, lifetimeForever, lifetimeOnce, lifetimeUntilQuit, lifetimePeriod, lifetimeUntilDate
    case period1h, period1d, period1w, editorNewTitle, editorEditTitle, editorApp, editorAnyApp, editorChooseApp
    case editorAction, editorDestination, editorTarget, targetAny, targetHost, targetDomain, targetAddresses, editorTargetInvalid
    case editorPort, editorPortPrompt, editorPortInvalid, editorProtocol, editorDirection, editorAny, editorDuration, editorExpires
    case editorNotes, alertsPending, alertsNoneTitle, alertsNoneText, alertsNoneSilent, alertsMore, alertWantsOut, alertWantsIn
    case alertMoreFlows, alertDuration, alertScope, scopeAny, scopeDomain, scopeHostPort, alertDefaultNote, alertCountdown
    case alertSigned, alertAccessibility, alertAllowHelp, alertBlockHelp, notifyBlockedTitle, notifyBlockedOne, notifyBlockedMany, logSearch
    case logPeriod, periodAll, periodHour, periodToday, periodWeek, logApp, logAllApps, logHost
    case logHostPrompt, logCount, logExport, logExported, logEmptyTitle, logEmptyText, logEmptyDemoText, logClearFilters
    case logToday, logYesterday, blocklistsHeader, blocklistsSubtitle, blocklistsImport, blocklistsEmptyTitle, blocklistsEmptyText, blocklistsDropHint
    case blocklistEntries, blocklistBlocked, blocklistEnabled, blocklistRename, blocklistName, blocklistImportedOn, blocklistImported, blocklistUnreadable
    case blocklistEmptyFile, settingsGeneral, settingsProtection, settingsNotifications, settingsData, settingsAbout, settingsLanguage, settingsAppearance
    case appearanceDark, appearanceLight, appearanceSystem, settingsLaunchAtLogin, settingsLaunchFailed, settingsKeepInMenuBar, settingsShowDock, settingsMenuBarHelp
    case settingsAlertTimeout, settingsSeconds, settingsDefaultHelp, settingsFilter, settingsRepair, settingsTurnOffFilter, settingsRefresh, settingsNotifyBlocks
    case settingsNotifyHelp, settingsNotifyDenied, settingsLogLimits, settingsKeepFor, settingsKeepUpTo, settingsDays, settingsEntries, settingsRulesData
    case settingsExportRules, settingsImportRules, settingsClearLog, settingsClearLogConfirm, settingsReset, settingsResetConfirm, settingsDataHelp, exportDone
    case importDone, importFailed, aboutVersion, aboutWebsite, aboutGitHub, aboutPrivacy, aboutPrivacyLine, extUnavailable
    case extWrongLocation, extNotInstalled, extActivating, extNeedsApproval, extFilterDisabled, extActive, extFailed, setupProgress
    case setupExploreDemo, setupFinish, setupWelcomeTitle, setupWelcomeText, setupPrivacyTitle, setupPrivacyText, setupPrivacyPoint1, setupPrivacyPoint2
    case setupPrivacyPoint3, setupExtensionTitle, setupExtensionText, setupActivate, setupApprovalPath, setupOpenSettings, setupUnavailable, setupMoveText
    case setupMoveButton, setupFilterTitle, setupFilterText, setupAllowFilter, setupBehaviourTitle, setupBehaviourText, setupDoneTitle, setupDoneText
    case setupDoneDemoText
    case navApps, appsSearch, appsFilter, appsFilterAllowed, appsFilterBlocked, appsFilterAsking, appsCount, appsSortRecent
    case appsSortBlocked, appsEmptyTitle, appsEmptyText, appsNoActivity, appsDetail, appsPolicyAsk, appsPolicyDefault, appsPolicyAllow
    case appsPolicyBlock, appsPolicyCustom, appsSetAllow, appsSetBlock, appsSetAsk, appsNewRule, appsShowConnections, flowShowInFinder
    case pause5, pause15, pause60, pauseUntilResumed, resumeIn, heroPausedTimedText, statusPausedFor, rulesDeleted
    case undo, ruleUsedNever, ruleUsed, ruleConflictDuplicate, ruleConflictOverridden, rulesTest, testerTitle, testerSubtitle
    case testerPickApp, testerDestination, testerDone, testerIncomplete, testerAllowed, testerBlocked, testerAsk, testerByRule
    case testerByList, testerLocal, testerDefault, testerNoRule, editorBroadBlock, editorBroadAllow, lifetime15, lifetime1h
    case alertUdpNote, logFilterReview, logReviewHelp, dashReviewTitle, dashReviewText, dashReviewButton, dashBlockedRecent, dashBlockedEmpty
    case kindWeb, kindSecureWeb, kindMail, kindNameLookup, kindTimeSync, kindPush, kindFileSharing, kindRemoteLogin
    case kindScreenSharing, kindPrinting, kindCalls, kindLocalDiscovery, kindTracking, kindSoftwareUpdate, kindLocalNetwork, kindIncoming
    case kindUnknown, costWeb, costMail, costNameLookup, costPush, costSharing, costCalls, costTracking
    case costUpdate, costIncoming, costUnknown, insightNote
    case monitorMode, monitorModeHelp, statusMonitoring, heroMonitoringText, monitorBannerTitle, monitorBannerText
    case monitorShow, monitorStart, reasonMonitoring, logFilterWouldBlock, logWouldBlockHelp, logExportHidden
    case logExportHelp, testerMonitorNote, settingsDiagnostics, diagMode, diagModeDemo, diagModeLive
    case diagExtension, diagSync, syncIdle, syncApplying, syncApplied, syncFailed
    case diagFilter, diagRunningSince, diagRulesLoaded, diagBlocklistHosts, diagHandled, diagOpen
    case diagWaiting, diagNoAnswer, diagRetry, diagCopy, diagCopied, diagUninstall
    case diagUninstallConfirm, diagUninstallMessage, diagUninstallButton, diagHelp, syncBannerTitle, syncBannerText
    case errorStateUnreadable
}

/// The text for each key, in English and in Portuguese (Portugal).
enum Strings {
    typealias Pair = (en: String, pt: String)

    static func text(_ key: L, _ language: Language) -> String {
        guard let pair = table[key] else { return key.rawValue }
        return language == .pt ? pair.pt : pair.en
    }

    static let table: [L: Pair] = {
        var all: [L: Pair] = [:]
        for part in [part0, part1, part2, part3, part4, part5, part6, part7] { all.merge(part) { first, _ in first } }
        return all
    }()

    private static let part0: [L: Pair] = [
        .add: ("Add", "Adicionar"),
        .cancel: ("Cancel", "Cancelar"),
        .save: ("Save", "Guardar"),
        .delete: ("Delete", "Apagar"),
        .edit: ("Edit", "Editar"),
        .duplicate: ("Duplicate", "Duplicar"),
        .back: ("Back", "Anterior"),
        .next: ("Next", "Seguinte"),
        .on: ("On", "Ligado"),
        .off: ("Off", "Desligado"),
        .actionAllow: ("Allow", "Permitir"),
        .actionBlock: ("Block", "Bloquear"),
        .stateAllowed: ("Allowed", "Permitida"),
        .stateBlocked: ("Blocked", "Bloqueada"),
        .statePending: ("Waiting", "A aguardar"),
        .directionOutbound: ("Outgoing", "Saída"),
        .directionInbound: ("Incoming", "Entrada"),
        .errorSaving: ("FilterWall could not save your changes.", "O FilterWall não conseguiu guardar as alterações."),
        .noResultsTitle: ("Nothing matches", "Sem resultados"),
        .noResultsText: ("Try a different search or clear the filters.", "Experimenta outra pesquisa ou limpa os filtros."),
        .filterAll: ("All", "Todas"),
        .unsignedWarning: ("This program is not signed, so it is identified by its location on disk.", "Este programa não está assinado, por isso é identificado pela sua localização no disco."),
        .navDashboard: ("Dashboard", "Painel"),
        .navConnections: ("Connections", "Ligações"),
        .navRules: ("Rules", "Regras"),
        .navLog: ("Log", "Registo"),
        .navBlocklists: ("Blocklists", "Listas de bloqueio"),
        .menuNewRule: ("New Rule…", "Nova regra…"),
        .menuFind: ("Find", "Pesquisar"),
        .menuProtection: ("Protection", "Proteção"),
        .menuAllowPending: ("Allow Waiting Connection", "Permitir a ligação a aguardar"),
        .menuBlockPending: ("Block Waiting Connection", "Bloquear a ligação a aguardar"),
        .menuSetupGuide: ("Setup Guide…", "Guia de configuração…"),
        .menuOpen: ("Open FilterWall", "Abrir o FilterWall"),
        .menuSettings: ("Settings…", "Definições…"),
        .menuQuit: ("Quit", "Sair"),
        .statusProtected: ("Protected", "Protegido"),
        .statusPaused: ("Paused", "Em pausa"),
        .statusBlockAll: ("Everything blocked", "Tudo bloqueado"),
        .statusDemo: ("Demo mode", "Modo Demo"),
        .heroProtectedText: ("FilterWall is watching every connection and applying your rules.", "O FilterWall está a ver todas as ligações e a aplicar as tuas regras."),
        .heroDemoText: ("The traffic below is simulated, so you can try every feature. No real connection is being filtered.", "O tráfego abaixo é simulado, para poderes experimentar tudo. Nenhuma ligação real está a ser filtrada."),
        .heroPausedText: ("Rules are not being applied. Every connection is allowed until you resume.", "As regras não estão a ser aplicadas. Todas as ligações são permitidas até retomares."),
        .heroBlockAllText: ("No app can reach the network. Switch Block All off to go back to your rules.", "Nenhuma app consegue chegar à rede. Desliga o Bloquear tudo para voltar às tuas regras."),
        .blockAll: ("Block All", "Bloquear tudo"),
        .blockAllOn: ("Blocking All", "A bloquear tudo"),
        .blockAllHelp: ("Cut every connection at once", "Corta todas as ligações de imediato"),
        .blockAllConfirmTitle: ("Switch Block All off?", "Desligar o Bloquear tudo?"),
        .blockAllConfirmMessage: ("Apps will be able to connect again, according to your rules.", "As apps voltam a poder ligar-se, de acordo com as tuas regras."),
        .blockAllConfirmButton: ("Switch Off", "Desligar"),
    ]

    private static let part1: [L: Pair] = [
        .pauseProtection: ("Pause Protection", "Pausar a proteção"),
        .resumeProtection: ("Resume Protection", "Retomar a proteção"),
        .pauseHelp: ("Allow everything for now, without applying rules", "Permite tudo por agora, sem aplicar regras"),
        .silentMode: ("Silent Mode", "Modo silencioso"),
        .silentModeHelp: ("No alerts: connections without a rule get the default action and are written to the log.", "Sem alertas: as ligações sem regra recebem a ação por omissão e ficam no registo."),
        .defaultAction: ("Default action", "Ação por omissão"),
        .defaultActionHelp: ("What happens to a connection that no rule covers and you did not answer.", "O que acontece a uma ligação sem regra e a que não respondeste."),
        .profile: ("Profile", "Perfil"),
        .profileHome: ("Home", "Casa"),
        .profileWork: ("Work", "Trabalho"),
        .profilePublic: ("Public Wi-Fi", "Wi-Fi público"),
        .profileAdd: ("New Profile…", "Novo perfil…"),
        .profileRename: ("Rename Profile…", "Mudar o nome do perfil…"),
        .profileDelete: ("Delete Profile", "Apagar o perfil"),
        .profileName: ("Profile name", "Nome do perfil"),
        .profileNew: ("New profile", "Novo perfil"),
        .demoBadge: ("Demo", "Demo"),
        .demoExplanation: ("Simulated traffic. No real connection is being filtered.", "Tráfego simulado. Nenhuma ligação real está a ser filtrada."),
        .demoBannerTitle: ("You are exploring in Demo mode", "Estás a explorar em Modo Demo"),
        .demoEnableFilter: ("Enable the Filter…", "Ativar o filtro…"),
        .introTagline: ("Every connection, in plain sight.", "Todas as ligações, à vista."),
        .introSkip: ("Skip the presentation", "Saltar a apresentação"),
        .dashDownload: ("Download", "Receção"),
        .dashUpload: ("Upload", "Envio"),
        .dashAllowedToday: ("Allowed today", "Permitidas hoje"),
        .dashBlockedToday: ("Blocked today", "Bloqueadas hoje"),
        .dashDefault: ("Default: %@", "Por omissão: %@"),
        .dashTopApps: ("Most active apps", "Apps mais ativas"),
        .dashTopHosts: ("Top destinations", "Destinos mais frequentes"),
        .dashRecent: ("Latest connections", "Últimas ligações"),
        .dashSeeAll: ("See All", "Ver todas"),
        .rankingEmpty: ("Nothing to rank yet in this period.", "Ainda não há dados neste período."),
        .rankingValue: ("%1$ld connections, %2$ld blocked, %3$@", "%1$ld ligações, %2$ld bloqueadas, %3$@"),
        .orbitTitle: ("Network view", "Vista de rede"),
        .orbitSubtitle: ("Your Mac in the centre and the apps talking right now. Click an app to see its connections.", "O teu Mac ao centro e as apps que estão a comunicar agora. Clica numa app para ver as ligações dela."),
        .orbitEmpty: ("No app is using the network right now.", "Nenhuma app está a usar a rede neste momento."),
        .orbitThisMac: ("This Mac", "Este Mac"),
        .orbitNodeHelp: ("%1$@: %2$ld recent connections, %3$ld blocked", "%1$@: %2$ld ligações recentes, %3$ld bloqueadas"),
        .orbitNodeHint: ("Shows this app's connections", "Mostra as ligações desta app"),
        .chartTraffic: ("Traffic", "Tráfego"),
        .chartTrafficSubtitle: ("Data received and sent", "Dados recebidos e enviados"),
        .chartRange: ("Period", "Período"),
        .chartTime: ("Time", "Hora"),
        .rangeMinute: ("Minute", "Minuto"),
        .rangeHour: ("Hour", "Hora"),
        .rangeDay: ("Day", "Dia"),
        .chartVerdicts: ("Allowed and blocked", "Permitidas e bloqueadas"),
        .chartVerdictsSubtitle: ("Connections decided in this period", "Ligações decididas neste período"),
        .connectionsSearch: ("Search apps, hosts and ports", "Pesquisar apps, anfitriões e portas"),
        .connectionsVerdict: ("Verdict", "Veredicto"),
    ]

    private static let part2: [L: Pair] = [
        .connectionsCount: ("%ld connections", "%ld ligações"),
        .connectionsArrange: ("Arrange", "Organizar"),
        .connectionsGroup: ("Group by", "Agrupar por"),
        .connectionsSort: ("Sort by", "Ordenar por"),
        .groupNone: ("No grouping", "Sem agrupar"),
        .groupApp: ("App", "App"),
        .groupHost: ("Host", "Anfitrião"),
        .sortNewest: ("Newest first", "Mais recentes"),
        .sortApp: ("App", "App"),
        .sortHost: ("Host", "Anfitrião"),
        .sortData: ("Most data", "Mais dados"),
        .connectionsPause: ("Pause List", "Pausar a lista"),
        .connectionsResume: ("Resume List", "Retomar a lista"),
        .connectionsPauseHelp: ("Freeze the list to read it. Connections keep being recorded.", "Congela a lista para a leres. As ligações continuam a ser registadas."),
        .connectionsClearApp: ("Show every app again", "Voltar a mostrar todas as apps"),
        .connectionsEmptyTitle: ("No connections yet", "Ainda sem ligações"),
        .connectionsEmptyText: ("Connections appear here the moment an app reaches the network.", "As ligações aparecem aqui no momento em que uma app chega à rede."),
        .flowCreateRule: ("Create Rule from This Connection", "Criar regra a partir desta ligação"),
        .flowCopyHost: ("Copy Host", "Copiar o anfitrião"),
        .flowShowApp: ("Show Only This App", "Mostrar só esta app"),
        .flowAccessibility: ("%1$@ to %2$@, port %3$ld, %4$@", "%1$@ para %2$@, porta %3$ld, %4$@"),
        .inspectorToggle: ("Show or hide details", "Mostrar ou ocultar os detalhes"),
        .inspectorEmptyTitle: ("Select a connection", "Seleciona uma ligação"),
        .inspectorEmptyText: ("Its details appear here, with a button to turn it into a rule.", "Os detalhes aparecem aqui, com um botão para a transformar numa regra."),
        .inspectorDestination: ("Destination", "Destino"),
        .inspectorHost: ("Host", "Anfitrião"),
        .inspectorAddress: ("Address", "Endereço"),
        .inspectorPort: ("Port", "Porta"),
        .inspectorProtocol: ("Protocol", "Protocolo"),
        .inspectorDirection: ("Direction", "Direção"),
        .inspectorActivity: ("Activity", "Atividade"),
        .inspectorStarted: ("Started", "Início"),
        .inspectorDuration: ("Duration", "Duração"),
        .inspectorReceived: ("Received", "Recebido"),
        .inspectorSent: ("Sent", "Enviado"),
        .inspectorStatus: ("Status", "Estado"),
        .inspectorOpen: ("Open", "Aberta"),
        .inspectorClosed: ("Closed", "Fechada"),
        .inspectorDecision: ("Decision", "Decisão"),
        .inspectorReason: ("Decided by", "Decidido por"),
        .inspectorOpenRule: ("Open Rule", "Abrir a regra"),
        .inspectorSignature: ("Code signature", "Assinatura de código"),
        .inspectorIdentifier: ("Identifier", "Identificador"),
        .inspectorTeam: ("Team", "Equipa"),
        .inspectorPath: ("Location", "Localização"),
        .reasonRule: ("A rule", "Uma regra"),
        .reasonBlocklist: ("A blocklist", "Uma lista de bloqueio"),
        .reasonBlockAll: ("Block All", "Bloquear tudo"),
        .reasonDefault: ("Default action", "Ação por omissão"),
        .reasonUser: ("Your answer", "A tua resposta"),
    ]

    private static let part3: [L: Pair] = [
        .reasonTimeout: ("Alert not answered", "Alerta sem resposta"),
        .reasonPaused: ("Protection paused", "Proteção em pausa"),
        .reasonSystem: ("System traffic", "Tráfego do sistema"),
        .reasonFailOpen: ("Filter error", "Erro do filtro"),
        .reasonPending: ("Waiting for you", "À tua espera"),
        .rulesHeader: ("Rules for %@", "Regras de %@"),
        .rulesDefaultLine: ("Connections with no rule: %@", "Ligações sem regra: %@"),
        .rulesNew: ("New Rule", "Nova regra"),
        .rulesSearch: ("Search rules", "Pesquisar regras"),
        .rulesEmptyTitle: ("No rules yet", "Ainda sem regras"),
        .rulesEmptyText: ("Create a rule, answer an alert, or drag an app here from the Finder.", "Cria uma regra, responde a um alerta ou arrasta uma app do Finder para aqui."),
        .rulesDropHint: ("Drop to create a rule for this app", "Larga para criar uma regra para esta app"),
        .rulesDropNotApp: ("That is not an app. Drag an app from the Finder.", "Isso não é uma app. Arrasta uma app do Finder."),
        .rulesPriorityTitle: ("How rules are chosen", "Como as regras são escolhidas"),
        .rulesPriorityText: ("The most specific rule wins. A rule for one app beats a rule for every app; an exact host or address beats a range, which beats a domain, which beats “anywhere”. A port, a protocol and a direction each make a rule more specific.\n\nWhen two rules are equally specific, Block wins. If they still tie, the one higher in the list is used. You can drag rules to reorder them.", "Ganha a regra mais específica. Uma regra para uma app ganha a uma regra para todas; um anfitrião ou endereço exato ganha a um intervalo, que ganha a um domínio, que ganha a “qualquer destino”. Uma porta, um protocolo e uma direção tornam a regra mais específica.\n\nQuando duas regras são igualmente específicas, ganha Bloquear. Se o empate se mantiver, usa-se a que está mais acima na lista. Podes arrastar as regras para as reordenar."),
        .ruleEnabled: ("Enabled", "Ativa"),
        .ruleEnable: ("Enable", "Ativar"),
        .ruleDisable: ("Disable", "Desativar"),
        .ruleAnyApp: ("any app", "qualquer app"),
        .ruleSentenceAllow: ("Allows %1$@ to connect %2$@", "Permite que %1$@ se ligue %2$@"),
        .ruleSentenceBlock: ("Blocks %1$@ from connecting %2$@", "Impede %1$@ de se ligar %2$@"),
        .ruleDestAny: ("anywhere", "a qualquer destino"),
        .ruleDestAnyOutbound: ("anywhere (outgoing only)", "a qualquer destino (só saída)"),
        .ruleDestAnyInbound: ("from anywhere (incoming only)", "a partir de qualquer origem (só entrada)"),
        .ruleDestTo: ("to %@", "a %@"),
        .ruleDestFrom: ("from %@ (incoming)", "a partir de %@ (entrada)"),
        .ruleSentencePort: ("on port %@", "na porta %@"),
        .ruleSentencePorts: ("on ports %@", "nas portas %@"),
        .ruleSentenceProtocol: ("over %@", "por %@"),
        .lifetimeForever: ("Forever", "Para sempre"),
        .lifetimeOnce: ("Once", "Uma vez"),
        .lifetimeUntilQuit: ("Until the app quits", "Até a app fechar"),
        .lifetimePeriod: ("For a period", "Durante um período"),
        .lifetimeUntilDate: ("Until %@", "Até %@"),
        .period1h: ("1 hour", "1 hora"),
        .period1d: ("1 day", "1 dia"),
        .period1w: ("1 week", "1 semana"),
        .editorNewTitle: ("New Rule", "Nova regra"),
        .editorEditTitle: ("Edit Rule", "Editar regra"),
        .editorApp: ("App", "App"),
        .editorAnyApp: ("Any app", "Qualquer app"),
        .editorChooseApp: ("Choose an App…", "Escolher uma app…"),
        .editorAction: ("Action", "Ação"),
        .editorDestination: ("Destination", "Destino"),
        .editorTarget: ("Applies to", "Aplica-se a"),
        .targetAny: ("Anywhere", "Qualquer destino"),
        .targetHost: ("One host", "Um anfitrião"),
        .targetDomain: ("A domain and its subdomains", "Um domínio e subdomínios"),
        .targetAddresses: ("An address or range", "Um endereço ou intervalo"),
        .editorTargetInvalid: ("This does not look valid. Check the example.", "Isto não parece válido. Vê o exemplo."),
    ]

    private static let part4: [L: Pair] = [
        .editorPort: ("Port", "Porta"),
        .editorPortPrompt: ("Any, 443 or 8000-8100", "Qualquer, 443 ou 8000-8100"),
        .editorPortInvalid: ("Use a port from 1 to 65535, or a range such as 8000-8100.", "Usa uma porta de 1 a 65535, ou um intervalo como 8000-8100."),
        .editorProtocol: ("Protocol", "Protocolo"),
        .editorDirection: ("Direction", "Direção"),
        .editorAny: ("Any", "Qualquer"),
        .editorDuration: ("Duration", "Duração"),
        .editorExpires: ("Expires", "Expira"),
        .editorNotes: ("Notes", "Notas"),
        .alertsPending: ("%ld waiting", "%ld a aguardar"),
        .alertsNoneTitle: ("Nothing is waiting", "Nada a aguardar"),
        .alertsNoneText: ("When an app with no rule tries to connect, the request appears here.", "Quando uma app sem regra tentar ligar-se, o pedido aparece aqui."),
        .alertsNoneSilent: ("Silent mode is on, so connections get the default action without asking.", "O modo silencioso está ligado, por isso as ligações recebem a ação por omissão sem perguntar."),
        .alertsMore: ("%ld more apps waiting", "Mais %ld apps a aguardar"),
        .alertWantsOut: ("wants to connect to", "quer ligar-se a"),
        .alertWantsIn: ("is receiving a connection from", "está a receber uma ligação de"),
        .alertMoreFlows: ("and %ld more connections", "e mais %ld ligações"),
        .alertDuration: ("Duration", "Duração"),
        .alertScope: ("Scope", "Âmbito"),
        .scopeAny: ("Any destination", "Qualquer destino"),
        .scopeDomain: ("Domain %@", "Domínio %@"),
        .scopeHostPort: ("This host and port", "Este anfitrião e porta"),
        .alertDefaultNote: ("With no answer: %@", "Sem resposta: %@"),
        .alertCountdown: ("%ld seconds left", "Faltam %ld segundos"),
        .alertSigned: ("%1$@ · Team %2$@", "%1$@ · Equipa %2$@"),
        .alertAccessibility: ("Connection alert: %1$@ to %2$@", "Alerta de ligação: %1$@ para %2$@"),
        .alertAllowHelp: ("Allow (⌘↩)", "Permitir (⌘↩)"),
        .alertBlockHelp: ("Block (⌘⌫)", "Bloquear (⌘⌫)"),
        .notifyBlockedTitle: ("%@ was blocked", "%@ foi bloqueada"),
        .notifyBlockedOne: ("Connection to %@ blocked.", "Ligação a %@ bloqueada."),
        .notifyBlockedMany: ("%1$ld connections blocked: %2$@", "%1$ld ligações bloqueadas: %2$@"),
        .logSearch: ("Search the log", "Pesquisar no registo"),
        .logPeriod: ("Period", "Período"),
        .periodAll: ("All time", "Desde sempre"),
        .periodHour: ("Last hour", "Última hora"),
        .periodToday: ("Today", "Hoje"),
        .periodWeek: ("Last 7 days", "Últimos 7 dias"),
        .logApp: ("App", "App"),
        .logAllApps: ("All apps", "Todas as apps"),
        .logHost: ("Host", "Anfitrião"),
        .logHostPrompt: ("Host or domain", "Anfitrião ou domínio"),
        .logCount: ("%ld entries", "%ld entradas"),
        .logExport: ("Export CSV", "Exportar CSV"),
        .logExported: ("Log exported.", "Registo exportado."),
        .logEmptyTitle: ("The log is empty", "O registo está vazio"),
        .logEmptyText: ("Every allowed and blocked connection is kept here, on this Mac only.", "Todas as ligações permitidas e bloqueadas ficam aqui, só neste Mac."),
        .logEmptyDemoText: ("Simulated connections show up here while Demo mode runs. They are never saved.", "As ligações simuladas aparecem aqui enquanto o Modo Demo corre. Nunca são guardadas."),
        .logClearFilters: ("Clear Filters", "Limpar filtros"),
        .logToday: ("Today", "Hoje"),
        .logYesterday: ("Yesterday", "Ontem"),
    ]

    private static let part5: [L: Pair] = [
        .blocklistsHeader: ("Blocklists", "Listas de bloqueio"),
        .blocklistsSubtitle: ("Hosts in an enabled list are blocked for every app, unless an app has its own rule.", "Os anfitriões de uma lista ativa são bloqueados para todas as apps, salvo se a app tiver uma regra própria."),
        .blocklistsImport: ("Import List…", "Importar lista…"),
        .blocklistsEmptyTitle: ("No blocklists", "Sem listas de bloqueio"),
        .blocklistsEmptyText: ("Import a file in hosts format or with one domain per line, or drag it into this window.", "Importa um ficheiro em formato hosts ou com um domínio por linha, ou arrasta-o para esta janela."),
        .blocklistsDropHint: ("Drop to import this list", "Larga para importar esta lista"),
        .blocklistEntries: ("hosts", "anfitriões"),
        .blocklistBlocked: ("connections blocked", "ligações bloqueadas"),
        .blocklistEnabled: ("List enabled", "Lista ativa"),
        .blocklistRename: ("Rename List", "Mudar o nome da lista"),
        .blocklistName: ("List name", "Nome da lista"),
        .blocklistImportedOn: ("Imported %@", "Importada a %@"),
        .blocklistImported: ("%1$ld hosts imported. %2$ld invalid lines and %3$ld duplicates skipped.", "%1$ld anfitriões importados. %2$ld linhas inválidas e %3$ld duplicados ignorados."),
        .blocklistUnreadable: ("That file could not be read as text.", "Não foi possível ler esse ficheiro como texto."),
        .blocklistEmptyFile: ("No valid hosts were found in that file.", "Não foram encontrados anfitriões válidos nesse ficheiro."),
        .settingsGeneral: ("General", "Geral"),
        .settingsProtection: ("Protection", "Proteção"),
        .settingsNotifications: ("Notifications", "Notificações"),
        .settingsData: ("Data", "Dados"),
        .settingsAbout: ("About", "Acerca"),
        .settingsLanguage: ("Language", "Idioma"),
        .settingsAppearance: ("Appearance", "Aparência"),
        .appearanceDark: ("Dark", "Escuro"),
        .appearanceLight: ("Light", "Claro"),
        .appearanceSystem: ("System", "Sistema"),
        .settingsLaunchAtLogin: ("Open at login", "Abrir no arranque"),
        .settingsLaunchFailed: ("macOS did not allow that change. Check Login Items in System Settings.", "O macOS não permitiu essa alteração. Vê os Itens de início de sessão nas Definições do Sistema."),
        .settingsKeepInMenuBar: ("Keep running in the menu bar when the window closes", "Continuar na barra de menus quando a janela fecha"),
        .settingsShowDock: ("Show the icon in the Dock", "Mostrar o ícone na Dock"),
        .settingsMenuBarHelp: ("The menu bar icon always shows the state of the protection.", "O ícone na barra de menus mostra sempre o estado da proteção."),
        .settingsAlertTimeout: ("Alert time limit", "Tempo limite dos alertas"),
        .settingsSeconds: ("%ld seconds", "%ld segundos"),
        .settingsDefaultHelp: ("The default action belongs to the “%@” profile. Each profile has its own.", "A ação por omissão pertence ao perfil “%@”. Cada perfil tem a sua."),
        .settingsFilter: ("Network filter", "Filtro de rede"),
        .settingsRepair: ("Reinstall Extension", "Reinstalar a extensão"),
        .settingsTurnOffFilter: ("Turn Filter Off", "Desligar o filtro"),
        .settingsRefresh: ("Check Again", "Verificar de novo"),
        .settingsNotifyBlocks: ("Notify me when a connection is blocked", "Notificar quando uma ligação é bloqueada"),
        .settingsNotifyHelp: ("Blocks from the same app within a few seconds arrive as one notification.", "Os bloqueios da mesma app em poucos segundos chegam numa só notificação."),
        .settingsNotifyDenied: ("Notifications are off for FilterWall. Allow them in System Settings.", "As notificações estão desligadas para o FilterWall. Permite-as nas Definições do Sistema."),
        .settingsLogLimits: ("Log", "Registo"),
        .settingsKeepFor: ("Keep entries for", "Guardar entradas durante"),
        .settingsKeepUpTo: ("Keep at most", "Guardar no máximo"),
        .settingsDays: ("%ld days", "%ld dias"),
        .settingsEntries: ("%@ entries", "%@ entradas"),
        .settingsRulesData: ("Rules and profiles", "Regras e perfis"),
        .settingsExportRules: ("Export…", "Exportar…"),
        .settingsImportRules: ("Import…", "Importar…"),
        .settingsClearLog: ("Clear Log", "Limpar o registo"),
        .settingsClearLogConfirm: ("Clear the whole log?", "Limpar o registo todo?"),
    ]

    private static let part6: [L: Pair] = [
        .settingsReset: ("Erase Everything", "Apagar tudo"),
        .settingsResetConfirm: ("Erase rules, profiles, blocklists and the log?", "Apagar regras, perfis, listas de bloqueio e o registo?"),
        .settingsDataHelp: ("Everything is stored on this Mac. Nothing is sent anywhere.", "Fica tudo guardado neste Mac. Nada é enviado para lado nenhum."),
        .exportDone: ("Rules and profiles exported.", "Regras e perfis exportados."),
        .importDone: ("%1$ld rules and %2$ld profiles imported.", "%1$ld regras e %2$ld perfis importados."),
        .importFailed: ("That file is not a FilterWall export.", "Esse ficheiro não é uma exportação do FilterWall."),
        .aboutVersion: ("Version %1$@ (%2$@)", "Versão %1$@ (%2$@)"),
        .aboutWebsite: ("Website", "Site"),
        .aboutGitHub: ("GitHub", "GitHub"),
        .aboutPrivacy: ("Privacy Policy", "Política de privacidade"),
        .aboutPrivacyLine: ("FilterWall collects no data. Connections, rules and the log stay on this Mac.", "O FilterWall não recolhe dados. As ligações, as regras e o registo ficam neste Mac."),
        .extUnavailable: ("This build cannot filter real traffic.", "Esta compilação não consegue filtrar tráfego real."),
        .extWrongLocation: ("FilterWall must be in the Applications folder.", "O FilterWall tem de estar na pasta Aplicações."),
        .extNotInstalled: ("The system extension is not installed.", "A extensão de sistema não está instalada."),
        .extActivating: ("Waiting for macOS…", "À espera do macOS…"),
        .extNeedsApproval: ("Waiting for your approval in System Settings.", "À espera da tua aprovação nas Definições do Sistema."),
        .extFilterDisabled: ("The extension is installed, but the filter is off.", "A extensão está instalada, mas o filtro está desligado."),
        .extActive: ("The filter is on and protecting this Mac.", "O filtro está ligado e a proteger este Mac."),
        .extFailed: ("Something went wrong: %@", "Algo correu mal: %@"),
        .setupProgress: ("Step %1$ld of %2$ld", "Passo %1$ld de %2$ld"),
        .setupExploreDemo: ("Explore in Demo Mode", "Explorar em Modo Demo"),
        .setupFinish: ("Start Using FilterWall", "Começar a usar o FilterWall"),
        .setupWelcomeTitle: ("Welcome to FilterWall", "Bem-vindo ao FilterWall"),
        .setupWelcomeText: ("See every connection your Mac makes as it happens, and decide, app by app, what is allowed.", "Vê todas as ligações que o teu Mac faz no momento em que acontecem e decide, app a app, o que é permitido."),
        .setupPrivacyTitle: ("What it does, and what it never collects", "O que faz, e o que nunca recolhe"),
        .setupPrivacyText: ("FilterWall looks at where each connection goes, never at what is inside it.", "O FilterWall vê para onde vai cada ligação, nunca o que vai lá dentro."),
        .setupPrivacyPoint1: ("Shows the app, the destination, the port and the amount of data of each connection.", "Mostra a app, o destino, a porta e a quantidade de dados de cada ligação."),
        .setupPrivacyPoint2: ("Allows or blocks according to your rules and your answers.", "Permite ou bloqueia de acordo com as tuas regras e as tuas respostas."),
        .setupPrivacyPoint3: ("No account, no analytics, no ads. Everything stays on this Mac.", "Sem conta, sem analytics, sem anúncios. Fica tudo neste Mac."),
        .setupExtensionTitle: ("Turn on the system extension", "Ativar a extensão de sistema"),
        .setupExtensionText: ("macOS only lets an app see network connections through a system extension that you approve.", "O macOS só deixa uma app ver as ligações de rede através de uma extensão de sistema aprovada por ti."),
        .setupActivate: ("Install the Extension", "Instalar a extensão"),
        .setupApprovalPath: ("Open System Settings › General › Login Items & Extensions › Network Extensions and switch FilterWall on.", "Abre Definições do Sistema › Geral › Itens de início de sessão e extensões › Extensões de rede e liga o FilterWall."),
        .setupOpenSettings: ("Open System Settings", "Abrir as Definições do Sistema"),
        .setupUnavailable: ("Filtering real traffic needs a build signed with Apple's Network Extension entitlement. Until then, Demo mode lets you use the whole app with simulated traffic.", "Filtrar tráfego real exige uma compilação assinada com a permissão Network Extension da Apple. Até lá, o Modo Demo deixa-te usar a app inteira com tráfego simulado."),
        .setupMoveText: ("macOS only turns on system extensions of apps that are in the Applications folder.", "O macOS só ativa extensões de sistema de apps que estejam na pasta Aplicações."),
        .setupMoveButton: ("Move to Applications", "Mover para Aplicações"),
        .setupFilterTitle: ("Allow the network filter", "Autorizar o filtro de rede"),
        .setupFilterText: ("macOS asks once whether FilterWall may filter network content. Choose Allow.", "O macOS pergunta uma vez se o FilterWall pode filtrar conteúdo de rede. Escolhe Permitir."),
        .setupAllowFilter: ("Turn the Filter On", "Ligar o filtro"),
        .setupBehaviourTitle: ("Choose how it behaves", "Escolhe como se comporta"),
        .setupBehaviourText: ("Pick a profile and what should happen to connections that no rule covers. You can change this at any time.", "Escolhe um perfil e o que deve acontecer às ligações sem regra. Podes mudar isto em qualquer altura."),
        .setupDoneTitle: ("All set", "Tudo pronto"),
        .setupDoneText: ("FilterWall is protecting this Mac. The first alerts will help you build your rules.", "O FilterWall está a proteger este Mac. Os primeiros alertas vão ajudar-te a criar as tuas regras."),
        .setupDoneDemoText: ("The filter is not on yet, so you will start in Demo mode with simulated traffic. You can turn the filter on later in Settings.", "O filtro ainda não está ligado, por isso vais começar em Modo Demo, com tráfego simulado. Podes ligar o filtro mais tarde nas Definições."),
    ]

    private static let part7: [L: Pair] = [
        .navApps: ("Apps", "Aplicações"),
        .appsSearch: ("Search apps", "Pesquisar apps"),
        .appsFilter: ("Show", "Mostrar"),
        .appsFilterAllowed: ("Allowed", "Permitidas"),
        .appsFilterBlocked: ("Blocked", "Bloqueadas"),
        .appsFilterAsking: ("No rule", "Sem regra"),
        .appsCount: ("Apps: %ld", "Apps: %ld"),
        .appsSortRecent: ("Most recent", "Mais recentes"),
        .appsSortBlocked: ("Most blocked", "Mais bloqueadas"),
        .appsEmptyTitle: ("No apps yet", "Ainda sem apps"),
        .appsEmptyText: ("Apps appear here as soon as they use the network or get a rule.", "As apps aparecem aqui assim que usarem a rede ou tiverem uma regra."),
        .appsNoActivity: ("No activity recorded", "Sem atividade registada"),
        .appsDetail: ("Destinations: %1$ld · last seen %2$@ ago", "Destinos: %1$ld · vista há %2$@"),
        .appsPolicyAsk: ("Asks every time", "Pergunta sempre"),
        .appsPolicyDefault: ("No rule: %@", "Sem regra: %@"),
        .appsPolicyAllow: ("Always allowed", "Sempre permitida"),
        .appsPolicyBlock: ("Always blocked", "Sempre bloqueada"),
        .appsPolicyCustom: ("Own rules: %ld", "Regras próprias: %ld"),
        .appsSetAllow: ("Allow Everything", "Permitir tudo"),
        .appsSetBlock: ("Block Everything", "Bloquear tudo"),
        .appsSetAsk: ("Ask Again", "Voltar a perguntar"),
        .appsNewRule: ("New Rule for This App…", "Nova regra para esta app…"),
        .appsShowConnections: ("Show Its Connections", "Mostrar as ligações dela"),
        .flowShowInFinder: ("Show in Finder", "Mostrar no Finder"),
        .pause5: ("Pause for 5 Minutes", "Pausar durante 5 minutos"),
        .pause15: ("Pause for 15 Minutes", "Pausar durante 15 minutos"),
        .pause60: ("Pause for 1 Hour", "Pausar durante 1 hora"),
        .pauseUntilResumed: ("Pause Until I Resume", "Pausar até eu retomar"),
        .resumeIn: ("Resume (%@ left)", "Retomar (faltam %@)"),
        .heroPausedTimedText: ("Rules are not being applied. Protection comes back by itself in %@.", "As regras não estão a ser aplicadas. A proteção volta sozinha daqui a %@."),
        .statusPausedFor: ("Paused · %@", "Em pausa · %@"),
        .rulesDeleted: ("Rules deleted: %ld", "Regras apagadas: %ld"),
        .undo: ("Undo", "Desfazer"),
        .ruleUsedNever: ("Never used", "Nunca usada"),
        .ruleUsed: ("Used %1$ld× · last %2$@ ago", "Usada %1$ld× · a última há %2$@"),
        .ruleConflictDuplicate: ("Duplicate: an identical rule above already applies", "Duplicada: já existe uma regra igual que se aplica"),
        .ruleConflictOverridden: ("Never applies: a block rule with the same conditions wins", "Nunca se aplica: ganha uma regra de bloqueio com as mesmas condições"),
        .rulesTest: ("Test a Connection", "Testar uma ligação"),
        .testerTitle: ("Test a connection", "Testar uma ligação"),
        .testerSubtitle: ("See what your rules would do, without opening any connection.", "Vê o que as tuas regras fariam, sem abrir nenhuma ligação."),
        .testerPickApp: ("Choose an app", "Escolhe uma app"),
        .testerDestination: ("Host or address", "Anfitrião ou endereço"),
        .testerDone: ("Done", "Concluído"),
        .testerIncomplete: ("Choose an app and enter a host or address and a port.", "Escolhe uma app e indica um anfitrião ou endereço e uma porta."),
        .testerAllowed: ("Would be allowed", "Seria permitida"),
        .testerBlocked: ("Would be blocked", "Seria bloqueada"),
        .testerAsk: ("You would be asked", "Seria feita a pergunta"),
        .testerByRule: ("Decided by the rule: %@", "Decidida pela regra: %@"),
        .testerByList: ("The host is on the blocklist “%@”.", "O anfitrião está na lista de bloqueio «%@»."),
        .testerLocal: ("Connections inside this Mac are never filtered.", "As ligações dentro deste Mac nunca são filtradas."),
        .testerDefault: ("No rule matches, so the default of the profile “%@” applies.", "Nenhuma regra corresponde, por isso aplica-se a ação por omissão do perfil «%@»."),
        .testerNoRule: ("No rule matches. An alert would let you decide.", "Nenhuma regra corresponde. Um alerta deixava-te decidir."),
        .editorBroadBlock: ("This blocks every app everywhere. Block All does the same with one switch and is easier to undo.", "Isto bloqueia todas as apps em todo o lado. O Bloquear tudo faz o mesmo com um só botão e desfaz-se mais facilmente."),
        .editorBroadAllow: ("This allows every app everywhere, so you will no longer be asked about anything.", "Isto permite todas as apps em todo o lado, por isso deixas de receber perguntas."),
        .lifetime15: ("For 15 minutes", "Durante 15 minutos"),
        .lifetime1h: ("For 1 hour", "Durante 1 hora"),
        .alertUdpNote: ("This kind of connection cannot wait long, so the countdown is short.", "Este tipo de ligação não pode esperar muito, por isso a contagem é curta."),
        .logFilterReview: ("To review", "Por rever"),
        .logReviewHelp: ("Connections that were allowed only because no rule covered them", "Ligações permitidas só porque nenhuma regra as abrangia"),
        .dashReviewTitle: ("Allowed without a rule: %ld connections", "Permitidas sem regra: %ld ligações"),
        .dashReviewText: ("Look them over and turn the ones that matter into rules.", "Dá-lhes uma vista de olhos e transforma em regras as que interessam."),
        .dashReviewButton: ("Review", "Rever"),
        .dashBlockedRecent: ("Latest blocked", "Últimos bloqueios"),
        .dashBlockedEmpty: ("Nothing has been blocked yet.", "Ainda não foi bloqueado nada."),
        .kindWeb: ("Looks like ordinary web traffic, not encrypted.", "Parece tráfego web normal, sem cifra."),
        .kindSecureWeb: ("Looks like encrypted web traffic: a site, an API or a sync service.", "Parece tráfego web cifrado: um site, uma API ou um serviço de sincronização."),
        .kindMail: ("Looks like email being sent or fetched.", "Parece correio eletrónico a ser enviado ou recebido."),
        .kindNameLookup: ("A name lookup: finding the address behind a host name.", "Uma consulta de nomes: descobrir o endereço por trás de um nome."),
        .kindTimeSync: ("Keeping the clock in sync.", "Manter o relógio certo."),
        .kindPush: ("A notification channel that stays open to deliver messages.", "Um canal de notificações que fica aberto para entregar mensagens."),
        .kindFileSharing: ("File sharing with another computer or a network drive.", "Partilha de ficheiros com outro computador ou um disco de rede."),
        .kindRemoteLogin: ("A remote terminal session.", "Uma sessão de terminal remota."),
        .kindScreenSharing: ("Screen sharing or remote desktop.", "Partilha de ecrã ou secretária remota."),
        .kindPrinting: ("Talking to a printer.", "Comunicação com uma impressora."),
        .kindCalls: ("Looks like a voice or video call being set up.", "Parece uma chamada de voz ou vídeo a ser estabelecida."),
        .kindLocalDiscovery: ("Looking for devices and services on your local network.", "Procura de dispositivos e serviços na tua rede local."),
        .kindTracking: ("The host name suggests analytics, advertising or usage reports.", "O nome do anfitrião sugere estatísticas, publicidade ou relatórios de utilização."),
        .kindSoftwareUpdate: ("The host name suggests a software update check or download.", "O nome do anfitrião sugere uma verificação ou transferência de atualizações."),
        .kindLocalNetwork: ("A device on your own network.", "Um dispositivo da tua própria rede."),
        .kindIncoming: ("Another device is trying to reach this app.", "Outro dispositivo está a tentar chegar a esta app."),
        .kindUnknown: ("Nothing in the port or the name says what this is for.", "Nada na porta ou no nome indica para que serve."),
        .costWeb: ("If blocked, the app may not load content or sign in.", "Se bloqueares, a app pode não carregar conteúdo ou iniciar sessão."),
        .costMail: ("If blocked, the app cannot send or receive mail there.", "Se bloqueares, a app não consegue enviar nem receber correio por ali."),
        .costNameLookup: ("If blocked, the app may fail to reach any host by name.", "Se bloqueares, a app pode não conseguir chegar a nenhum anfitrião pelo nome."),
        .costPush: ("If blocked, notifications from the app may arrive late or not at all.", "Se bloqueares, as notificações da app podem chegar tarde ou não chegar."),
        .costSharing: ("If blocked, that share, session or device stops being reachable from this app.", "Se bloqueares, essa partilha, sessão ou dispositivo deixa de estar acessível a partir desta app."),
        .costCalls: ("If blocked, calls may not connect or may lose audio and video.", "Se bloqueares, as chamadas podem não ligar ou ficar sem som e imagem."),
        .costTracking: ("Blocking it rarely breaks anything the app does for you.", "Bloquear raramente estraga algo que a app faça por ti."),
        .costUpdate: ("If blocked, the app may stop receiving updates.", "Se bloqueares, a app pode deixar de receber atualizações."),
        .costIncoming: ("If blocked, others cannot connect to this app; what you start yourself still works.", "Se bloqueares, os outros não se conseguem ligar a esta app; o que tu iniciares continua a funcionar."),
        .costUnknown: ("If something stops working after blocking, you can change the rule at any time.", "Se algo deixar de funcionar depois de bloqueares, podes mudar a regra em qualquer altura."),
        .insightNote: ("A guess from the port and the name, made on this Mac.", "Um palpite a partir da porta e do nome, feito neste Mac."),
        .monitorMode: ("Monitor Only", "Só monitorizar"),
        .monitorModeHelp: ("Nothing is blocked and nothing asks. FilterWall records what your rules would have done, so you can tune them first.", "Nada é bloqueado e nada pergunta. O FilterWall regista o que as tuas regras teriam feito, para as afinares primeiro."),
        .statusMonitoring: ("Monitoring", "A monitorizar"),
        .heroMonitoringText: ("Every connection is allowed. What your rules would block is only recorded.", "Todas as ligações são permitidas. O que as tuas regras bloqueariam fica só registado."),
        .monitorBannerTitle: ("Monitoring only: nothing is being blocked", "Só a monitorizar: nada está a ser bloqueado"),
        .monitorBannerText: ("Would have been blocked so far: %ld", "Teriam sido bloqueadas até agora: %ld"),
        .monitorShow: ("Show Them", "Ver quais"),
        .monitorStart: ("Start Blocking", "Começar a bloquear"),
        .reasonMonitoring: ("Monitoring only", "Só monitorização"),
        .logFilterWouldBlock: ("Would block", "Bloquearia"),
        .logWouldBlockHelp: ("Allowed only because FilterWall was monitoring. With monitoring off, this connection is blocked.", "Permitida só porque o FilterWall estava a monitorizar. Com a monitorização desligada, esta ligação é bloqueada."),
        .logExportHidden: ("Export CSV Without Addresses", "Exportar CSV sem endereços"),
        .logExportHelp: ("Without addresses, each host and address becomes a stand-in such as host-1, so the file is safe to share.", "Sem endereços, cada anfitrião e endereço passa a um substituto como host-1, para o ficheiro poder ser partilhado."),
        .testerMonitorNote: ("Monitoring is on, so for now it is allowed.", "A monitorização está ligada, por isso por agora é permitida."),
        .settingsDiagnostics: ("Diagnostics", "Diagnóstico"),
        .diagMode: ("Mode", "Modo"),
        .diagModeDemo: ("Demo (simulated traffic)", "Demo (tráfego simulado)"),
        .diagModeLive: ("Live (real traffic)", "Real (tráfego verdadeiro)"),
        .diagExtension: ("System extension", "Extensão de sistema"),
        .diagSync: ("Rules sent to the filter", "Regras enviadas ao filtro"),
        .syncIdle: ("Nothing sent yet", "Ainda nada enviado"),
        .syncApplying: ("Checking…", "A verificar…"),
        .syncApplied: ("Applied at %@", "Aplicadas às %@"),
        .syncFailed: ("Not applied", "Não aplicadas"),
        .diagFilter: ("What the filter reports", "O que o filtro reporta"),
        .diagRunningSince: ("Running since", "A correr desde"),
        .diagRulesLoaded: ("Rules loaded", "Regras carregadas"),
        .diagBlocklistHosts: ("Blocklist hosts loaded", "Anfitriões de listas carregados"),
        .diagHandled: ("Connections handled", "Ligações tratadas"),
        .diagOpen: ("Open connections", "Ligações abertas"),
        .diagWaiting: ("Waiting for an answer", "À espera de resposta"),
        .diagNoAnswer: ("The filter is not answering.", "O filtro não está a responder."),
        .diagRetry: ("Send Again", "Enviar de novo"),
        .diagCopy: ("Copy Report", "Copiar relatório"),
        .diagCopied: ("Report copied. It holds no hosts, addresses or app names.", "Relatório copiado. Não contém anfitriões, endereços nem nomes de apps."),
        .diagUninstall: ("Remove the Filter…", "Remover o filtro…"),
        .diagUninstallConfirm: ("Remove the filter and its system extension?", "Remover o filtro e a extensão de sistema?"),
        .diagUninstallMessage: ("FilterWall stops filtering and goes back to Demo mode. Your rules are kept. macOS may ask for your password.", "O FilterWall deixa de filtrar e volta ao Modo Demo. As tuas regras ficam guardadas. O macOS pode pedir a tua palavra-passe."),
        .diagUninstallButton: ("Remove", "Remover"),
        .diagHelp: ("States and counts only. Nothing here leaves your Mac.", "Só estados e contagens. Nada disto sai do teu Mac."),
        .syncBannerTitle: ("Your changes are not reaching the filter", "As tuas alterações não estão a chegar ao filtro"),
        .syncBannerText: ("The filter keeps using the last rules it received.", "O filtro continua a usar as últimas regras que recebeu."),
        .errorStateUnreadable: ("Your saved rules could not be read, so FilterWall started fresh. The old file was kept as state.unreadable.json.", "Não foi possível ler as tuas regras guardadas, por isso o FilterWall começou de novo. O ficheiro antigo ficou guardado como state.unreadable.json."),
    ]
}
