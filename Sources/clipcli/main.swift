import Foundation
import ClipCore

/// Small maintenance / verification CLI. It shares `ClipCore` with the app so
/// automated acceptance can inspect the real database without UI automation.
///
/// Usage:
///   clipcli list [--limit N] [--json]
///   clipcli stats
///   clipcli dir
///   clipcli add --text "..." [--source App]
///   clipcli clear [--keep-pinned]
///   clipcli prune [--max-items N] [--max-age-days N]

struct Arguments {
    let command: String
    private var flags: [String: String] = [:]
    private var switches: Set<String> = []

    init(_ raw: [String]) {
        command = raw.first ?? "list"
        var index = 1
        while index < raw.count {
            let token = raw[index]
            if token.hasPrefix("--") {
                let name = String(token.dropFirst(2))
                if index + 1 < raw.count, !raw[index + 1].hasPrefix("--") {
                    flags[name] = raw[index + 1]
                    index += 2
                } else {
                    switches.insert(name)
                    index += 1
                }
            } else {
                index += 1
            }
        }
    }

    func value(_ name: String) -> String? { flags[name] }
    func has(_ name: String) -> Bool { switches.contains(name) }
    func int(_ name: String) -> Int? { flags[name].flatMap(Int.init) }
}

func die(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

let arguments = Arguments(Array(CommandLine.arguments.dropFirst()))
let store: ClipStore
do {
    store = try ClipStore()
} catch {
    die("无法打开数据库：\(error.localizedDescription)")
}

let formatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "zh_CN")
    formatter.dateFormat = "MM-dd HH:mm:ss"
    return formatter
}()

func describe(_ item: ClipItem) -> String {
    let pin = item.isPinned ? "📌" : "  "
    let kind = item.kind.rawValue.padding(toLength: 6, withPad: " ", startingAt: 0)
    let time = formatter.string(from: item.createdAt)
    let source = item.sourceApp ?? "-"
    return "\(pin) #\(item.id) \(time) \(kind) \(item.byteSize)B [\(source)] \(item.preview)"
}

switch arguments.command {
case "list", "dump":
    let limit = arguments.int("limit") ?? 20
    let items: [ClipItem]
    do {
        items = try store.recent(limit: limit)
    } catch {
        die("查询失败：\(error.localizedDescription)")
    }

    if arguments.has("json") {
        let payload: [[String: Any]] = items.map { item in
            [
                "id": item.id,
                "kind": item.kind.rawValue,
                "preview": item.preview,
                "byteSize": item.byteSize,
                "pinned": item.isPinned,
                "createdAt": ISO8601DateFormatter().string(from: item.createdAt),
                "sourceApp": item.sourceApp ?? NSNull(),
                "text": item.text ?? NSNull(),
                "blob": item.blob ?? NSNull(),
            ]
        }
        let data = try JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys])
        print(String(decoding: data, as: UTF8.self))
    } else {
        if items.isEmpty { print("（历史为空）") }
        for item in items { print(describe(item)) }
    }

case "stats":
    let count = (try? store.count()) ?? 0
    let dbSize = (try? FileManager.default.attributesOfItem(atPath: store.databaseURL.path))?[.size] as? Int ?? 0
    let blobs = (try? FileManager.default.contentsOfDirectory(atPath: store.blobDirectory.path).count) ?? 0
    print("条目数: \(count)")
    print("数据库: \(store.databaseURL.path) (\(dbSize) B)")
    print("图片块: \(blobs)")

case "dir":
    print("数据目录: \(store.directory.path)")
    print("数据库:   \(store.databaseURL.path)")
    print("图片目录: \(store.blobDirectory.path)")

case "add":
    guard let text = arguments.value("text") else { die("缺少 --text") }
    do {
        let outcome = try store.insert(.text(text), sourceApp: arguments.value("source"))
        print("ok \(outcome)")
    } catch {
        die("写入失败：\(error.localizedDescription)")
    }

case "clear":
    do {
        let removed = try store.deleteAll(keepPinned: arguments.has("keep-pinned"))
        print("已删除 \(removed) 条")
    } catch {
        die("清空失败：\(error.localizedDescription)")
    }

case "prune":
    let policy = RetentionPolicy(
        maxItems: arguments.int("max-items") ?? RetentionPolicy.default.maxItems,
        maxAgeDays: arguments.int("max-age-days") ?? RetentionPolicy.default.maxAgeDays
    )
    do {
        let removed = try store.prune(policy: policy)
        print("已清理 \(removed) 条")
    } catch {
        die("清理失败：\(error.localizedDescription)")
    }

case "help", "--help", "-h":
    print("""
    clipcli <command>
      list   [--limit N] [--json]    列出历史
      stats                          统计信息
      dir                            显示数据目录
      add    --text "..." [--source] 手动插入一条（用于测试）
      clear  [--keep-pinned]         清空历史
      prune  [--max-items N] [--max-age-days N]
    """)

default:
    die("未知命令：\(arguments.command)（用 clipcli help 查看）")
}