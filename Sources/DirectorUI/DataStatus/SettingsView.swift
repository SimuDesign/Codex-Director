import SwiftUI
import DirectorCore

/// The single settings destination for 0.2. Index status and privacy remain
/// together so recovery and data-boundary explanations are discoverable.
public struct SettingsView: View {
    @ObservedObject private var model: DirectorAppModel
    @EnvironmentObject private var languageStore: AppLanguageStore
    @EnvironmentObject private var themeStore: AppThemeStore
    @Environment(\.capabilityHistoryPresentationSource) private var historySourceFromEnvironment
    @State private var confirmDelete = false
    @State private var confirmClearCapabilityHistory = false
    @State private var isClearingCapabilityHistory = false
    @State private var operationError: String?
    @State private var showsCapabilityExport = false
    @State private var showsCapabilityRestore = false

    public init(model: DirectorAppModel) { _model = ObservedObject(wrappedValue: model) }

    public var body: some View {
        DirectorEditorialFrame {
            GeometryReader { viewport in
                ScrollView {
                    DirectorPageContentFrame(workspaceWidth: viewport.size.width) {
                        VStack(alignment: .leading, spacing: 0) {
                            DirectorEditorialHero(
                                eyebrow: nil,
                                title: t("nav.settings", "Settings"),
                                titleAccent: nil,
                                subtitle: nil,
                                symbolName: DirectorSymbol.settings,
                                tone: .blue,
                                compact: viewport.size.width < DirectorPageLayout.compactBreakpoint
                            )

                            section(ordinal: "01", titleKey: "settings.languageAppearance", fallback: "Language & appearance", tone: .blue) {
                                VStack(alignment: .leading, spacing: DirectorSpacing.space3) {
                                    LabeledContent(t("settings.language", "Language")) {
                                        languagePicker
                                    }
                                    LabeledContent(t("settings.appearance", "Theme")) {
                                        themePicker
                                    }
                                    Toggle(
                                        t("settings.menuBar", "Show in menu bar"),
                                        isOn: Binding(
                                            get: { model.menuBarEnabled },
                                            set: { model.setMenuBarEnabled($0) }
                                        )
                                    )
                                    .toggleStyle(.switch)
                                    .accessibilityHint(t("settings.menuBar.hint", "Show a privacy-safe weekly quota summary in the macOS menu bar."))
                                }
                            }
                            section(ordinal: "02", titleKey: "settings.index.title", fallback: "Index", tone: .ice) {
                                labeledRow(t("settings.index.status", "Status"), indexStatus)
                                if model.backgroundRefreshError != nil {
                                    Text(t("settings.index.backgroundError", "Background update failed; showing the last available data."))
                                        .font(DirectorTypography.supporting)
                                        .foregroundStyle(DirectorColor.status(.failure))
                                }
                                if model.indexingProgress.totalFiles > 0 {
                                    ProgressView(value: Double(model.indexingProgress.processedFiles), total: Double(model.indexingProgress.totalFiles))
                                    labeledRow(t("settings.index.files", "Files"), "\(model.indexingProgress.processedFiles)/\(model.indexingProgress.totalFiles)")
                                }
                                if model.indexingError != nil {
                                    VStack(alignment: .leading, spacing: DirectorSpacing.space2) {
                                        Text(t("settings.index.errorHeading", "Indexing failed"))
                                            .font(DirectorTypography.supporting)
                                            .foregroundStyle(DirectorColor.status(.failure))
                                        Text(t("settings.index.retryHint", "Retry the update from this screen when the data source is available again."))
                                            .font(DirectorTypography.supporting)
                                    }
                                }
                                if let date = model.lastIndexCompletedAt {
                                    labeledRow(t("settings.index.lastIndexed", "Last indexed"), languageStore.localizer.date(date))
                                } else {
                                    labeledRow(t("settings.index.lastIndexed", "Last indexed"), t("settings.index.notAvailable", "Not available"))
                                }
                                labeledRow(t("settings.index.lastSourceCheck", "Last source check"), model.sourceDataLastCheckedAt.map { languageStore.localizer.date($0) } ?? t("settings.index.notAvailable", "Not available"))
                                labeledRow(t("settings.index.statisticsThrough", "Statistics through"), model.statisticsWindow.map { languageStore.localizer.date($0.end) } ?? t("settings.index.notAvailable", "Not available"))
                                if let schedule = model.refreshScheduleState {
                                    if let retry = schedule.sourceRetryDate {
                                        labeledRow(t("settings.index.sourceRetry", "Source retry"), languageStore.localizer.date(retry))
                                    }
                                    if let retry = schedule.projectionRetryDate {
                                        labeledRow(t("settings.index.projectionRetry", "Statistics retry"), languageStore.localizer.date(retry))
                                    }
                                }
                                HStack(spacing: DirectorSpacing.space3) {
                                    DirectorRefreshButton(
                                        label: t("settings.updateNow", "Update now"),
                                        runningLabel: t("home.refresh.running", "Refreshing…"),
                                        hint: t("home.refresh.hint", "Refresh capabilities, quota and recent usage data."),
                                        isRefreshing: model.isRefreshing,
                                        isAvailable: model.coordinator != nil && model.configuration != nil,
                                        size: .settings,
                                        action: { Task { await model.startIndexing() } }
                                    )
                                    Button(t("settings.delete", "Delete derived index"), role: .destructive) { confirmDelete = true }
                                        .buttonStyle(DirectorSecondaryActionButtonStyle(size: .settings, destructive: true))
                                        .disabled(model.isIndexing || model.store == nil)
                                }
                            }
                            section(ordinal: "03", titleKey: "settings.migration.title", fallback: "Capability migration", tone: .teal) {
                                Text(t("settings.migration.body", "Create an open ZIP package containing selected Agents, Skills and instructions. Plugins and external requirements are recorded as lists only."))
                                    .font(DirectorTypography.body)
                                Text(t("settings.migration.localWarning", "The package is an unencrypted local file. Source capability files are never modified, and the package is written only to the location you choose."))
                                    .font(DirectorTypography.supporting)
                                    .foregroundStyle(DirectorColor.textSecondary)
                                HStack(spacing: DirectorSpacing.space3) {
                                    Button(t("settings.migration.export", "Export capability package")) {
                                        showsCapabilityExport = true
                                    }
                                    .buttonStyle(DirectorPrimaryActionButtonStyle(size: .settings))
                                    .disabled(model.capabilityExportCoordinator == nil || model.isCapabilityExporting || model.isCapabilityRestoring)
                                    .accessibilityHint(t("settings.migration.exportHint", "Choose content, run a safety preflight, then save a local ZIP package."))
                                    Button(t("settings.migration.restore", "Restore capability package")) {
                                        showsCapabilityRestore = true
                                    }
                                    .buttonStyle(DirectorSecondaryActionButtonStyle(size: .settings))
                                    .disabled(model.capabilityRestoreCoordinator == nil || model.isCapabilityExporting || model.isCapabilityRestoring)
                                    .accessibilityHint(t("settings.migration.restoreHint", "Verify a trusted local package, map projects manually, then add only missing files. Undo moves unchanged items to a private quarantine without deleting them."))
                                }
                                Text(t("settings.migration.restoreQuarantine", "Restore cleanup and Undo never delete restored objects. Verified unchanged items move to a private quarantine that the result can reveal in Finder."))
                                    .font(DirectorTypography.supporting)
                                    .foregroundStyle(DirectorColor.textSecondary)
                            }
                            section(ordinal: "04", titleKey: "settings.privacy.title", fallback: "Privacy", tone: .mint) {
                                Text(t("settings.privacy.body", "Codex Director runs locally. It reads resources and session logs read-only; prompts, responses, arguments, and output text are not stored."))
                                    .font(DirectorTypography.body)
                                Text(t("settings.privacy.sourceBoundary", "Source resources and session files are never modified. Capability exports are unencrypted local files written only to a location you choose. Deleting derived data preserves evaluations and classification corrections."))
                                    .font(DirectorTypography.supporting)
                                    .foregroundStyle(DirectorColor.textSecondary)
                                Text(t("settings.privacy.historyRetention", "Capability change history is stored locally as safe metadata only. It is retained separately from the derived index and does not store source paths, document bodies or diffs."))
                                    .font(DirectorTypography.supporting)
                                    .foregroundStyle(DirectorColor.textSecondary)
                                Button {
                                    confirmClearCapabilityHistory = true
                                } label: {
                                    if isClearingCapabilityHistory {
                                        ProgressView().controlSize(.small)
                                        Text(t("settings.history.clearing", "Clearing history…"))
                                    } else {
                                        Text(t("settings.history.clear", "Clear capability change history"))
                                    }
                                }
                                .buttonStyle(DirectorSecondaryActionButtonStyle(size: .settings, destructive: true))
                                .disabled(isClearingCapabilityHistory)
                                .accessibilityHint(t("settings.history.clearHint", "Permanently clears retained local change events and establishes a new baseline on the next normal refresh."))
                            }
                            section(ordinal: "05", titleKey: "settings.diagnostics.title", fallback: "Diagnostics", tone: .teal) {
                                labeledRow(t("settings.diagnostics.parser", "Parser version"), RolloutEventDecoder.parserVersion)
                                let quotaDiagnostics = model.accountUsageRefreshDiagnostics
                                labeledRow(
                                    t("settings.diagnostics.quotaStatus", "Allowance refresh"),
                                    quotaDiagnostics.isRefreshing
                                        ? t("settings.diagnostics.quotaRefreshing", "Refreshing")
                                        : t("settings.diagnostics.quotaIdle", "Idle")
                                )
                                labeledRow(
                                    t("settings.diagnostics.quotaLastSuccess", "Last allowance success"),
                                    diagnosticDate(quotaDiagnostics.lastSuccessfulAt)
                                )
                                labeledRow(
                                    t("settings.diagnostics.quotaLastAttempt", "Latest allowance attempt"),
                                    diagnosticDate(quotaDiagnostics.latestAttemptAt)
                                )
                                labeledRow(
                                    t("settings.diagnostics.quotaFailure", "Latest allowance failure"),
                                    quotaFailureLabel(quotaDiagnostics.failureCategory)
                                )
                                labeledRow(
                                    t("settings.diagnostics.quotaNextRefresh", "Next allowance refresh"),
                                    diagnosticDate(quotaDiagnostics.nextDeadline)
                                )
                                if model.diagnosticsLoading {
                                    ProgressView(t("settings.diagnostics.loading", "Loading diagnostics…")).controlSize(.small)
                                } else if let diagnostics = model.presentationDiagnostics {
                                    labeledRow(t("settings.diagnostics.coverage", "Coverage notices"), "\(diagnostics.parserCoverageFindingCount)")
                                    labeledRow(t("settings.diagnostics.sessions", "Indexed sessions"), "\(diagnostics.sessionCount)")
                                    labeledRow(t("settings.diagnostics.partial", "Partial sessions"), "\(diagnostics.partialCoverageSessionCount)")
                                    let reasons = diagnostics.coverageReasonSessionCounts
                                    labeledRow(t("settings.diagnostics.reason.decoder", "Decoder"), "\(reasons.decoder)")
                                    labeledRow(t("settings.diagnostics.reason.unrecognized", "Unrecognized events"), "\(reasons.unrecognizedEvent)")
                                    labeledRow(t("settings.diagnostics.reason.invocation", "Call attribution or extraction"), "\(reasons.invocationExtraction)")
                                    labeledRow(t("settings.diagnostics.reason.token", "Token parsing"), "\(reasons.tokenUsage)")
                                    labeledRow(t("settings.diagnostics.reason.legacy", "Unknown (older partial records)"), "\(reasons.legacyUnknown)")
                                    Text(t("settings.diagnostics.reason.note", "Reason counts are affected sessions; one session may appear in more than one reason."))
                                        .font(DirectorTypography.supporting)
                                        .foregroundStyle(DirectorColor.textSecondary)
                                } else {
                                    labeledRow(t("settings.diagnostics.coverage", "Coverage notices"), "—")
                                }
                                if model.diagnosticsError != nil {
                                    Text(t("settings.diagnostics.failed", "Diagnostics are unavailable."))
                                        .font(DirectorTypography.supporting)
                                        .foregroundStyle(DirectorColor.status(.failure))
                                }
                                Text(t("settings.diagnostics.limitations", "Missing timestamps and unresolved capabilities are excluded from precise recent capability rankings; unassociated projects remain in overall totals but not project-specific views."))
                                    .font(DirectorTypography.supporting)
                                    .foregroundStyle(DirectorColor.textSecondary)
                            }
                            section(ordinal: "06", titleKey: "settings.about.title", fallback: "About", tone: .blue) {
                                labeledRow(t("settings.author", "Author"), "七木 Simu")
                                labeledRow(t("settings.version", "Version"), appVersion)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
        .confirmationDialog(t("settings.delete.confirmTitle", "Delete derived index?"), isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(t("settings.delete", "Delete derived index"), role: .destructive) { Task { do { try await model.deleteDerivedData() } catch { operationError = "settings.delete.failed" } } }
            Button(t("common.cancel", "Cancel"), role: .cancel) {}
        } message: {
            Text(t("settings.delete.confirmBody", "Only the derived index is removed. Original resources and session files remain unchanged. Capability change history is retained."))
        }
        .confirmationDialog(t("settings.history.clearConfirmTitle", "Clear capability change history?"), isPresented: $confirmClearCapabilityHistory, titleVisibility: .visible) {
            Button(t("settings.history.clearConfirm", "Clear history"), role: .destructive) {
                isClearingCapabilityHistory = true
                Task {
                    do {
                        _ = try await historySource.clearLoader()
                        isClearingCapabilityHistory = false
                    } catch {
                        isClearingCapabilityHistory = false
                        operationError = "settings.history.clearFailed"
                    }
                }
            }
            Button(t("common.cancel", "Cancel"), role: .cancel) {}
        } message: {
            Text(t("settings.history.clearConfirmBody", "This permanently clears local capability change history. Earlier records cannot be rebuilt from current files; the next normal refresh establishes a new baseline. Source files, evaluations, folders and the derived index remain unchanged."))
        }
        .alert(t("settings.operationError", "Operation failed"), isPresented: Binding(get: { operationError != nil }, set: { if !$0 { operationError = nil } })) { Button(t("common.cancel", "Cancel"), role: .cancel) {} } message: { Text(t(operationError ?? "settings.operationError", "Unable to complete this operation.")) }
        .sheet(isPresented: $showsCapabilityExport) {
            CapabilityExportSheet(model: model)
                .environmentObject(languageStore)
        }
        .sheet(isPresented: $showsCapabilityRestore) {
            CapabilityRestoreSheet(model: model)
                .environmentObject(languageStore)
        }
        // Refresh diagnostics if an index pass finishes while Settings stays open.
        .task(id: model.lastIndexCompletedAt) { await model.loadDiagnosticsIfNeeded() }
    }

    private var languagePicker: some View {
        Picker(t("settings.language.accessibilityLabel", "Language"), selection: Binding(get: { languageStore.language }, set: { languageStore.setLanguage($0) })) {
            Text("简体中文").tag(AppLanguage.simplifiedChinese)
            Text("English").tag(AppLanguage.english)
        }
        .pickerStyle(.menu)
        .labelsHidden()
        .accessibilityValue(languageStore.language.pickerTitle)
    }

    private var themePicker: some View {
        DirectorOutlinedSegmentedControl(
            t("settings.appearance", "Theme"),
            selection: Binding(get: { themeStore.theme }, set: { themeStore.setTheme($0) }),
            options: [
                .init(value: .light, title: t("settings.appearance.light", "Light")),
                .init(value: .dark, title: t("settings.appearance.dark", "Dark"))
            ]
        )
        .labelsHidden()
        .fixedSize()
        .accessibilityValue(themeStore.theme == .light ? t("settings.appearance.light", "Light") : t("settings.appearance.dark", "Dark"))
    }

    private func diagnosticDate(_ date: Date?) -> String {
        date.map { languageStore.localizer.date($0) }
            ?? t("settings.index.notAvailable", "Not available")
    }

    private func quotaFailureLabel(_ category: AccountUsageRefreshFailureCategory?) -> String {
        guard let category else {
            return t("settings.diagnostics.quotaFailure.none", "None")
        }
        switch category {
        case .unavailable:
            return t("settings.diagnostics.quotaFailure.unavailable", "Source unavailable")
        case .launchFailed:
            return t("settings.diagnostics.quotaFailure.launchFailed", "Reader could not start")
        case .timedOut:
            return t("settings.diagnostics.quotaFailure.timedOut", "Timed out")
        case .outputTooLarge:
            return t("settings.diagnostics.quotaFailure.outputTooLarge", "Response too large")
        case .malformedResponse:
            return t("settings.diagnostics.quotaFailure.malformedResponse", "Malformed response")
        case .protocolError:
            return t("settings.diagnostics.quotaFailure.protocolError", "Protocol error")
        case .invalidValue:
            return t("settings.diagnostics.quotaFailure.invalidValue", "Invalid value")
        case .incomplete:
            return t("settings.diagnostics.quotaFailure.incomplete", "Incomplete response")
        case .cancelled:
            return t("settings.diagnostics.quotaFailure.cancelled", "Cancelled")
        case .unknown:
            return t("settings.diagnostics.quotaFailure.unknown", "Unknown")
        }
    }

    private var indexStatus: String {
        switch model.presentationState {
        case .initial: return t("settings.index.notIndexed", "Not indexed")
        case .indexing: return t("settings.index.running", "Indexing…")
        case .failure: return t("settings.index.errorHeading", "Indexing failed")
        case .empty: return t("settings.index.empty", "No indexed data")
        case .loaded: return model.sourceDataFresh ? t("settings.index.ready", "Ready") : t("settings.index.stale", "Needs update")
        case .preview: return t("settings.index.preview", "Preview data")
        }
    }

    private var appVersion: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        return version ?? "1.7.2"
    }

    private var historySource: CapabilityHistoryPresentationSource {
        historySourceFromEnvironment ?? CapabilityHistoryPresentationSource.make(model: model)
    }

    private func section<Content: View>(ordinal: String, titleKey: String, fallback: String, tone: DirectorAccentTone, @ViewBuilder content: () -> Content) -> some View {
        DirectorSectionBand(ordinal: ordinal, title: t(titleKey, fallback), tone: tone) {
            content()
        }
    }

    private func labeledRow(_ label: String, _ value: String) -> some View {
        HStack { Text(label); Spacer(); Text(value).foregroundStyle(DirectorColor.textSecondary) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityValue(value)
    }

    private func t(_ key: String, _ fallback: String) -> String { languageStore.localizer.text(key, fallback: fallback) }
}
