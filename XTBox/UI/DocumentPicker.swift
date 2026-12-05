//
//  DocumentPicker.swift
//  XT盒子
//
//  选固件：注册过的自定义类型 cn.niumark.xtbox.firmware（.bin），再退回 public.data / public.item。
//  用 asCopy: true —— 让系统把文件复制进 App 沙盒，iCloud 里没下载完、或第三方文件提供方
//  不支持就地打开时也不会选不动（原来 asCopy: false 遇到这两种情况表现在「点不动 / 变灰」）。
//

import SwiftUI
import UniformTypeIdentifiers

struct DocumentPicker: UIViewControllerRepresentable {

    /// 选中的文件 URL（可多选时只取第一个）
    var onPick: ([URL]) -> Void

    init(onPick: @escaping ([URL]) -> Void) {
        self.onPick = onPick
    }

    private var contentTypes: [UTType] {
        var types: [UTType] = []
        if let t = UTType("cn.niumark.xtbox.firmware") { types.append(t) }
        if let t = UTType(filenameExtension: "bin") { types.append(t) }
        types.append(.data)
        types.append(.item)          // 最后兜底：任何文件都能选，不再出现灰掉的 .bin
        return types
    }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let vc = UIDocumentPickerViewController(forOpeningContentTypes: contentTypes,
                                                asCopy: true)
        vc.allowsMultipleSelection = false
        vc.delegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {

        private let parent: DocumentPicker

        init(parent: DocumentPicker) {
            self.parent = parent
        }

        func documentPicker(_ controller: UIDocumentPickerViewController,
                            didPickDocumentsAt urls: [URL]) {
            parent.onPick(urls)
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            parent.onPick([])
        }
    }
}
