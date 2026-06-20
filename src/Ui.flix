///
/// 操作状態の型（View Model）。
///
/// 「操作（Terminal の handleKey）が書き込み、描画（Renderer の view）が読み取る」共有の語彙。
/// 操作にも描画にも属さないため、どちらの消費側にも置かず中立の葉モジュールに置く。
/// IO もドメイン依存も持たない。
///
mod Ui {

    ///
    /// 画面のモード。
    ///
    pub enum Mode with Eq, ToString {
        ///
        /// カーソルで行を選んでいる通常状態。
        ///
        case Browsing
        ///
        /// 新しいタスク名を文字入力している状態。引数は入力途中の文字列。
        ///
        case Editing(String)
    }

    ///
    /// 操作状態。
    ///
    /// - `cursor`: いま選択している行の番号（0 始まり）。先頭(0)は「追加」行。
    /// - `mode`  : 通常状態か、文字入力中か。
    ///
    pub type alias UiState = {
        cursor = Int32,
        mode = Mode
    }

}
