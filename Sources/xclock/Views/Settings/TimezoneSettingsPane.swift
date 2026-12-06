import SwiftUI

struct TimezoneSettingsPane: View {
    @State private var settings = AppSettings.shared
    @State private var navigation = SettingsNavigation.shared
    @State private var clock = ClockEngine.shared
    @State private var selectedZoneID: String?
    @State private var dropTargetID: String?

    private var l10n: L10n { L10n(settings: settings) }

    var body: some View {
        Form {
            SettingsPaneHeader(tab: .timezones)

            Section {
                ForEach(settings.favorites) { zone in
                    timezoneRow(zone: zone)
                }
                listControlBar
            } header: {
                HStack(alignment: .firstTextBaseline) {
                    SettingsSectionTitle(
                        title: l10n.t("收藏的时区", "Favorite Time Zones"),
                        note: l10n.t("\(settings.favorites.count) 个", "\(settings.favorites.count)")
                    )
                    Spacer()
                    Button(l10n.t("添加时区…", "Add Time Zone…"), systemImage: "plus") {
                        navigation.showAddTimezoneSheet = true
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
            } footer: {
                Text(l10n.t(
                    "点圆点把它设为菜单栏时区。拖动可调整世界时钟里的顺序，前缀代码显示在菜单栏时间前面。",
                    "Click the circle to show a zone in the menu bar. Drag to reorder the world clock. The code appears before the menu bar time."
                ))
            }
        }
        .settingsFormStyle()
        .sheet(isPresented: $navigation.showAddTimezoneSheet) {
            AddTimezoneSheet()
        }
    }

    // MARK: Row

    private func timezoneRow(zone: FavoriteTimezone) -> some View {
        let now = clock.minuteNow
        let isActive = zone.id == settings.activeTimezoneID
        let isSelected = zone.id == selectedZoneID
        let isDropTarget = zone.id == dropTargetID
        let index = settings.favorites.firstIndex(where: { $0.id == zone.id }) ?? 0

        return HStack(spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.tertiary)
                    .frame(width: 14)
                    .help(l10n.t("拖动排序", "Drag to reorder"))

                Button {
                    setActive(zone)
                } label: {
                    Image(systemName: isActive ? "largecircle.fill.circle" : "circle")
                        .font(.system(size: 14))
                        .foregroundStyle(isActive ? Color.accentColor : Color.secondary)
                }
                .buttonStyle(.plain)
                .help(l10n.t("设为菜单栏时区", "Show in Menu Bar"))

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(zone.displayName(isChinese: settings.isChineseUI))
                            .lineLimit(1)
                        if isActive {
                            Text(l10n.t("菜单栏", "Menu Bar"))
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(Color.accentColor)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(Color.accentColor.opacity(0.14)))
                        }
                    }
                    Text("\(zone.id) · \(zone.utcOffsetString(at: now)) · \(MenuBarFormatter.relativeDayAndDiffLabel(for: zone, at: now, isChinese: settings.isChineseUI))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .contentShape(Rectangle())
            .draggable(zone.id) {
                Text(zone.displayName(isChinese: settings.isChineseUI))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            }

            Spacer(minLength: 6)

            AliasField(alias: zone.alias, placeholder: l10n.t("代码", "CODE")) { newAlias in
                settings.updateAlias(for: zone.id, alias: newAlias)
            }
            .multilineTextAlignment(.center)
            .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
            .frame(width: 64)
            .help(l10n.t("菜单栏时间前显示的前缀代码", "Prefix code shown before the menu bar time"))

            VStack(alignment: .trailing, spacing: 1) {
                Text(
                    MenuBarFormatter.timeString(
                        for: now,
                        in: zone.timeZone,
                        use24Hour: settings.use24Hour,
                        showAmPm: settings.showAmPm,
                        showSeconds: false,
                        isChinese: settings.isChineseUI
                    )
                )
                .font(.system(size: 13, weight: .medium))
                .monospacedDigit()

                Text(
                    MenuBarFormatter.dateSegmentString(
                        for: now,
                        in: zone.timeZone,
                        showMonthDay: true,
                        showWeekday: true,
                        isChinese: settings.isChineseUI
                    )
                )
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
            .frame(width: 76, alignment: .trailing)
        }
        .padding(.vertical, 3)
        .padding(.horizontal, 6)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(isSelected ? Color.accentColor.opacity(0.12) : Color.clear)
        )
        .overlay {
            // The dropped zone takes this row's place (moving the others up or down), so the whole row is
            // marked rather than the gap above it, which would suggest "insert before".
            if isDropTarget {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(Color.accentColor, lineWidth: 1.5)
            }
        }
        .padding(.horizontal, -6)
        .contentShape(Rectangle())
        .simultaneousGesture(TapGesture().onEnded { selectedZoneID = zone.id })
        .dropDestination(for: String.self) { items, _ in
            guard let movedID = items.first else { return false }
            moveZone(movedID, onto: zone.id)
            return true
        } isTargeted: { targeted in
            if targeted {
                dropTargetID = zone.id
            } else if dropTargetID == zone.id {
                dropTargetID = nil
            }
        }
        .contextMenu {
            Button(l10n.t("设为菜单栏时区", "Show in Menu Bar")) { setActive(zone) }
                .disabled(isActive)
            Divider()
            Button(l10n.t("上移", "Move Up")) { settings.moveFavoriteUp(id: zone.id) }
                .disabled(index == 0)
            Button(l10n.t("下移", "Move Down")) { settings.moveFavoriteDown(id: zone.id) }
                .disabled(index >= settings.favorites.count - 1)
            Divider()
            Button(l10n.t("移除", "Remove"), role: .destructive) { remove(zone.id) }
                .disabled(settings.favorites.count <= 1)
        }
    }

    // MARK: + / − bar

    private var listControlBar: some View {
        HStack(spacing: 0) {
            Button {
                navigation.showAddTimezoneSheet = true
            } label: {
                Image(systemName: "plus")
                    .frame(width: 24, height: 20)
                    .contentShape(Rectangle())
            }
            .help(l10n.t("添加时区…", "Add Time Zone…"))

            Divider()
                .frame(height: 14)
                .padding(.horizontal, 2)

            Button {
                if let id = selectedZoneID { remove(id) }
            } label: {
                Image(systemName: "minus")
                    .frame(width: 24, height: 20)
                    .contentShape(Rectangle())
            }
            .disabled(selectedZoneID == nil || settings.favorites.count <= 1)
            .help(l10n.t("移除所选时区", "Remove Selected Time Zone"))

            Spacer()

            Text(l10n.t("\(settings.favorites.count) 个时区", "\(settings.favorites.count) time zones"))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .buttonStyle(.borderless)
    }

    // MARK: Actions

    private func setActive(_ zone: FavoriteTimezone) {
        settings.activeTimezoneID = zone.id
        clock.refreshAndReschedule()
    }

    private func remove(_ id: String) {
        guard settings.favorites.count > 1 else { return }
        settings.removeFavorite(id: id)
        if selectedZoneID == id { selectedZoneID = nil }
    }

    /// Moves the dragged zone into the target's position.
    private func moveZone(_ id: String, onto targetID: String) {
        dropTargetID = nil
        guard id != targetID,
              let from = settings.favorites.firstIndex(where: { $0.id == id }),
              let to = settings.favorites.firstIndex(where: { $0.id == targetID }) else { return }
        var list = settings.favorites
        let item = list.remove(at: from)
        list.insert(item, at: to)
        withAnimation(.snappy(duration: 0.2)) {
            settings.favorites = list
        }
        selectedZoneID = id
    }
}

// MARK: - Alias Field

/// Edits a time zone's menu bar code. The text is saved on Return or when the field loses focus; an empty
/// entry is refused and longer text is cut to the saved length, and the field then shows what was saved.
private struct AliasField: View {
    let alias: String
    let placeholder: String
    let onCommit: (String) -> Void

    @State private var draft = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        TextField(placeholder, text: $draft)
            .textFieldStyle(.roundedBorder)
            .focused($isFocused)
            .onAppear { draft = alias }
            .onChange(of: alias) { _, saved in
                if !isFocused { draft = saved }
            }
            .onChange(of: draft) { _, text in
                // Keep the field to the length that is saved.
                if text.count > AppSettings.maxAliasLength {
                    draft = String(text.prefix(AppSettings.maxAliasLength))
                }
            }
            .onChange(of: isFocused) { _, focused in
                if !focused { commit() }
            }
            .onSubmit(commit)
    }

    private func commit() {
        onCommit(draft)
        draft = alias
    }
}

// MARK: - Add Timezone Sheet

struct AddTimezoneSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var settings = AppSettings.shared
    @State private var clock = ClockEngine.shared
    @State private var query: String = ""

    private var l10n: L10n { L10n(settings: settings) }

    private var searchResults: [FavoriteTimezone] {
        let raw = TimezoneCatalog.search(query, at: clock.minuteNow)
        let favIDs = Set(settings.favorites.map(\.id))
        // Already-added zones go last; otherwise keep the catalog's order (stable).
        return raw.enumerated().sorted { lhs, rhs in
            let lAdded = favIDs.contains(lhs.element.id)
            let rAdded = favIDs.contains(rhs.element.id)
            if lAdded != rAdded { return !lAdded && rAdded }
            return lhs.offset < rhs.offset
        }.map(\.element)
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                Text(l10n.t("添加时区", "Add Time Zone"))
                    .font(.headline)

                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField(
                        l10n.t("搜索城市、国家、三字码或偏移（如 里斯本 / 巴西 / SFO / UTC+9）…", "Search city, country, code (SFO), IANA ID, or UTC offset…"),
                        text: $query
                    )
                    .textFieldStyle(.plain)
                    if !query.isEmpty {
                        Button { query = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                )
            }
            .padding(16)

            Divider()

            List {
                if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    let curatedIDs = Set(TimezoneCatalog.curated.map(\.id))
                    let all = searchResults
                    Section(l10n.t("常用", "Popular")) {
                        ForEach(all.filter { curatedIDs.contains($0.id) }) { candidateRow($0) }
                    }
                    let rest = all.filter { !curatedIDs.contains($0.id) }
                    Section(l10n.t("全部时区 · \(rest.count) 个，按 UTC 偏移排序", "All Time Zones · \(rest.count), by UTC Offset")) {
                        ForEach(rest) { candidateRow($0) }
                    }
                } else {
                    let results = searchResults
                    if results.isEmpty {
                        Text(l10n.t("没有找到匹配的时区", "No matching time zones"))
                            .foregroundStyle(.secondary)
                    } else {
                        Section(l10n.t("\(results.count) 个结果", "\(results.count) Results")) {
                            ForEach(results) { candidateRow($0) }
                        }
                    }
                }
            }
            .listStyle(.inset)

            Divider()

            HStack {
                Text(l10n.t("添加后可在列表中自定义前缀代码", "Customize prefix codes anytime after adding"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button(l10n.done) {
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .frame(width: 520, height: 560)
    }

    private func candidateRow(_ item: FavoriteTimezone) -> some View {
        let now = clock.minuteNow
        let isAdded = settings.favorites.contains(where: { $0.id == item.id })

        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(item.displayName(isChinese: settings.isChineseUI))
                        .fontWeight(.medium)
                    Text(item.alias)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Color.primary.opacity(0.08)))
                }
                Text("\(item.id) · \(item.utcOffsetString(at: now)) · \(MenuBarFormatter.relativeDayAndDiffLabel(for: item, at: now, isChinese: settings.isChineseUI))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            VStack(alignment: .trailing, spacing: 1) {
                Text(
                    MenuBarFormatter.timeString(
                        for: now,
                        in: item.timeZone,
                        use24Hour: settings.use24Hour,
                        showAmPm: settings.showAmPm,
                        showSeconds: false,
                        isChinese: settings.isChineseUI
                    )
                )
                .font(.system(size: 13, weight: .medium))
                .monospacedDigit()

                Text(
                    MenuBarFormatter.dateSegmentString(
                        for: now,
                        in: item.timeZone,
                        showMonthDay: true,
                        showWeekday: true,
                        isChinese: settings.isChineseUI
                    )
                )
                .font(.caption2)
                .foregroundStyle(.secondary)
            }

            if isAdded {
                Text(l10n.added)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 52, alignment: .trailing)
            } else {
                Button(l10n.add) {
                    settings.addFavorite(item)
                }
                .controlSize(.small)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(.vertical, 2)
    }
}
