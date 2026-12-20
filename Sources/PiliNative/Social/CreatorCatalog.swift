import SwiftUI

struct CreatorComics: View {
  let mid: Int64
  struct ListData: Decodable {
    struct Row: Decodable, Identifiable {
      let param: String, title: String?, cover: String?, styles: String?, label: String?
      var id: String { param }
    }
    let item: [Row]?, count: Int?
  }
  struct Selected: Identifiable {
    let url: URL
    var id: URL { url }
  }
  @State private var selected: Selected?
  var body: some View {
    PageList(empty: "暂无漫画") { cursor in
      let pg = Int(cursor ?? "1") ?? 1
      let r = try await BiliAPI.shared.read(
        "/x/v2/space/comic",
        [
          "vmid": String(mid), "platform": "ios", "mobi_app": "iphone", "pn": String(pg),
          "ps": "20", "qn": "32",
        ], host: "app.bilibili.com", as: ListData.self)
      let items = r.item ?? []
      return Page(
        items: items, next: (!items.isEmpty && pg * 20 < (r.count ?? 0)) ? String(pg + 1) : nil)
    } row: { r in
      Button {
        if let n = Int64(r.id), n > 0,
          let u = URL(string: "https://manga.bilibili.com/detail/mc\(n)")
        {
          selected = .init(url: u)
        }
      } label: {
        PosterRow(
          cover: r.cover.flatMap(httpsURL), title: r.title ?? "漫画",
          lines: [r.styles ?? ""], accent: r.label, width: 72)
      }.buttonStyle(.plain).seasonCover(r.cover ?? "")
    }.navigationTitle("漫画").piliSheet(item: $selected) { p in SitePage(url: p.url) }
  }
}
struct CreatorGuards: View {
  let mid: Int64
  var name: String? = nil, total: Int? = nil
  @EnvironmentObject private var accounts: AccountContext
  private struct Ranked: Identifiable { let rank: Int, member: Payload.Row; var id: Int64 { member.uid } }
  struct Payload: Decodable {
    struct Row: Decodable, Identifiable {
      let uid: Int64, username, face: String?, guard_level: Int?
      var id: Int64 { uid }
    }
    let guard_top_list: [Row]?, has_more: Int?
  }
  var body: some View {
    PageList(empty: "暂无大航海成员", autoMore: true) { cursor in
      try await load(cursor)
    } row: { entry in
      row(entry)
    }.id(accounts.state.active).navigationTitle(caption)
  }
  private var caption: String {
    let prefix: String = name.map { owner in owner + "的" } ?? ""
    let count: String = total.map { number in "（" + String(number) + "）" } ?? ""
    return prefix + "舰队" + count
  }
  private func row(_ entry: Ranked) -> some View {
    let member: Payload.Row = entry.member
    let name: String = member.username ?? "用户"
    let avatar: URL? = member.face.flatMap(httpsURL)
    let tag: String? = member.guard_level.flatMap { level in
      switch level {
      case 1: return "总督"
      case 2: return "提督"
      case 3: return "舰长"
      default: return nil
      }
    }
    let color: Color = member.guard_level == 1 ? .red : (member.guard_level == 2 ? .purple : .blue)
    return PlainRowLink {
      CreatorSpace(mid: member.uid, name: name)
    } label: {
      RankedPersonRow(rank: entry.rank, avatar: avatar, name: name, tag: tag, tagColor: color)
    }
  }
  private func load(_ cursor: String?) async throws -> Page<Ranked> {
    let page = Int(cursor ?? "1") ?? 1
    let query: [String: String] = ["page": String(page), "page_size": "20", "ruid": String(mid)]
    let owner: String = accounts.state.active ?? ""
    let r = try await BiliAPI.shared.read(
      "/xlive/app-ucenter/v1/guard/MainGuardCardAll", query,
      host: "api.live.bilibili.com", expectedAccount: owner, as: Payload.self)
    let rows: [Payload.Row] = r.guard_top_list ?? []
    let base: Int = (page - 1) * 20
    let items: [Ranked] = rows.enumerated().map { Ranked(rank: base + $0.offset + 1, member: $0.element) }
    let next: String? = (r.has_more == 1 && !rows.isEmpty) ? String(page + 1) : nil
    return Page(items: items, next: next)
  }
}
