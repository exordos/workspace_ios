//
//  StickerAssembly.swift
//  Workspace
//
//  
//

import SwiftUI

struct StickerAssembly {

    func assemble(with uuid: String, responseData: StickerResponseData?) -> some View {
        let model = Sticker(uuid: uuid)
        let viewModel = StickerViewModel(apiClient: WorkspaceAPIClient.current, model: model, responseData: responseData)
        let view = StickerView(viewModel: viewModel)
        return view
    }
}
