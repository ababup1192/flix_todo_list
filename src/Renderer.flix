///
/// 描画レイヤ（純粋）。
///
/// 操作状態（`Ui.UiState`）とタスク一覧（`Todo.TodoList`）を画面文字列へ射影する純粋関数だけを持つ。
/// IO は持たない（画面への出力は Terminal の `draw` が担う）。`escapeChar` を引数で受けることで、
/// テスト時に目印文字を注入して取り消し線などを検証できる。
///
mod Renderer {

    use Ui.Mode
    use Ui.UiState

    ///
    /// 操作状態と一覧から画面全体の文字列を作る。
    ///
    /// `escapeChar` には ESC 文字（描画側が渡す）。完了タスクは取り消し線で囲む。
    ///
    pub def view(escapeChar: String, uiState: UiState, list: Todo.TodoList): String =
        let header = match uiState#mode {
            case Mode.Browsing   => "TODO リスト   ↑/↓ 移動 ・ Space/Enter 選択 ・ d 削除 ・ q 終了"
            case Mode.Editing(_) => "新規タスク入力   文字入力 ・ Enter 確定 ・ Backspace 削除 ・ ESC 取消"
        };
        // 先頭に「追加」行、その下にタスク（一覧 index j は表示行 j+1）
        let taskLines = List.mapWithIndex(
            (index, task) -> renderTask(escapeChar, uiState#cursor, index, task), list);
        String.intercalate("\n", List.append(header :: "" :: renderAddRow(uiState) :: Nil, taskLines))

    ///
    /// タスク 1 行分の表示文字列。選択行に `❯`、完了は `[x]` ＋ 取り消し線。
    ///
    /// 一覧 index `index` のタスクは表示上 `index + 1` 行目（追加行が 0 行目）。
    ///
    def renderTask(escapeChar: String, cursor: Int32, index: Int32, task: Todo.Task): String =
        let pointer = if (cursor == index + 1) "❯" else " ";
        let box     = if (task#done) "[x]" else "[ ]";
        let label   = if (task#done) "${escapeChar}[9m${task#label}${escapeChar}[0m" else task#label;
        "${pointer} ${box} ${label}"

    ///
    /// 先頭の「追加」行（入力中はその入力欄）の表示文字列。
    ///
    def renderAddRow(uiState: UiState): String =
        match uiState#mode {
            case Mode.Editing(buffer) => "❯ ＋ ${buffer}▌"
            case Mode.Browsing        =>
                let pointer = if (uiState#cursor == 0) "❯" else " ";
                "${pointer} ＋ タスクを追加"
        }

}
