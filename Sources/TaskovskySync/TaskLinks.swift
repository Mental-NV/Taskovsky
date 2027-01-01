import Foundation

extension AccountWorkspace {
    /// The fragment's list is a hint for the web UI. Following an old address
    /// resolves the scoped ID against today's account even after a move.
    public func taskLinkID(_ address: String) -> String? {
        guard state.schema == 3, let path = address.range(of: "/webapp/#"),
              !address[..<path.lowerBound].hasSuffix("/"),
              let origin = try? ServerOrigin(String(address[..<path.lowerBound])), origin == profile.origin,
              let uri = URLComponents(string: address), uri.user == nil, uri.password == nil,
              uri.query == nil, uri.percentEncodedPath == "/webapp/", let fragment = uri.percentEncodedFragment
        else { return nil }
        let parts = fragment.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 4, parts[0] == "p", !parts[1].isEmpty, parts[2] == "tasks", !parts[3].isEmpty
        else { return nil }
        return String(parts[3]).removingPercentEncoding
    }

    public func taskLinkTarget(_ address: String) -> AccountRecord? {
        guard let id = taskLinkID(address) else { return nil }
        return linkRecord(id)
    }

    func linkRecord(_ id: String) -> AccountRecord? {
        guard state.schema == 3 else { return nil }
        let target: AccountRecord?
        if id.hasPrefix("shared/") {
            guard supportsTeamFilters, !state.paused else { return nil }
            target = state.sharedReviews.lazy.flatMap(\.tasks).first { $0.task.key.searchID == id }?.task
        } else {
            guard let key = try? RecordKey(profile: profile, scope: .personal, kind: "task", id: id) else { return nil }
            target = state.records[key] ?? state.planningRecords.first { $0.key == key }
        }
        guard let target, target.key.profile == profile, !target.deleted, target.payload["lifecycle"] == .string("active")
        else { return nil }
        return target
    }

    public func taskAddress(_ item: AccountRecord) -> String? {
        guard item.key.profile == profile, item.key.kind == "task", let current = linkRecord(item.key.searchID),
              current.key == item.key, let project = current.projectID else { return nil }
        let segment = project == inbox && item.key.scope == .personal ? "inbox" : project
        // Personal IDs and list UUIDs use the unreserved ASCII alphabet.
        let id = current.key.searchID.replacingOccurrences(of: "/", with: "%2F")
        return profile.origin.value + "/webapp/#p/" + segment + "/tasks/" + id
    }

    public func taskLink(for key: RecordKey) -> String? {
        guard key.profile == profile, key.kind == "task", let task = linkRecord(key.searchID),
              let title = task.title, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let address = taskAddress(task) else { return nil }
        return MarkdownLink.formatted(label: title, address: address)
    }
}

extension AccountSearch {
    public func taskLinkSuggestions(_ query: String) -> [Hit] {
        hits.filter { hit in
            guard let title = hit.record.title, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return false
            }
            return query.isEmpty || title.range(of: query, options: .caseInsensitive, locale: .current) != nil
        }.sorted { a, b in
            if a.record.isClosed != b.record.isClosed { return !a.record.isClosed }
            let order = (a.record.title ?? "").localizedCompare(b.record.title ?? "")
            if order != .orderedSame { return order == .orderedAscending }
            return a.id.searchID.utf16.lexicographicallyPrecedes(b.id.searchID.utf16)
        }
    }
}
