///
/// ターミナル環境のレイヤ。
///
/// 端末装置との入出力(IO)と、その入力解釈（純粋）を担う。IO はこのモジュールに集約し、
/// ドメイン（Todo）の `apply` は一切呼ばない。操作状態の型は `Ui`、画面文字列の組み立ては
/// `Renderer` に分離してある。
///
/// 純粋部は性質の異なる 2 つが同居している点に注意：
/// - `decode*` / `Key`：**端末プロトコル寄り**（生バイト → `Key`）。端末の仕様に紐づく。
/// - `handleKey`系 / `Step` / `clampCursor`：**端末非依存の操作ポリシー**（`Key` + `Ui.UiState` →
///   `Step`／`Todo.TodoAction`）。矢印で移動・Enter で決定…というキーマップ仕様で、端末装置には依存しない。
///
/// いまは凝集（キー入力 UI の仕様として連動して変わる）のため 1 モジュールに同居させているが、
/// 第 2 のフロントエンド（GUI/Web 等）が現れたら、`handleKey`系を `Input` モジュールへ抽出できる接縫。
/// （その際 `Key`/`decode*` は中立葉、`handleKey`系はポリシー側、が筋。）
///
mod Terminal {

    import java.lang.Character
    import java.lang.System
    import java.io.InputStreamReader
    import java.nio.charset.StandardCharsets

    use Ui.Mode
    use Ui.UiState

    ///
    /// 物理キー（生の入力コードを文脈に依存せずデコードしたもの）。
    ///
    pub enum Key with Eq, ToString {
        case ArrowUp
        case ArrowDown
        case Enter
        case Space
        case Backspace
        case Escape
        case Printable(String)
        case Eof
        case Ignore
    }

    ///
    /// キーボード入力の効果。
    ///
    /// 「1 キー読み取る」という操作を効果として表すことで、controller は reader を引き回さずに
    /// `Terminal.Keyboard.readKey()` を呼ぶだけでよくなる。実体（reader / raw モード）は
    /// `runWithRawTerminal` ハンドラが持つ。
    ///
    pub eff Keyboard {
        def readKey(): Key
    }

    ///
    /// `handleKey` の結果。
    ///
    pub enum Step {
        ///
        /// 続行する。`uiState` は次の操作状態、`action` は logic へ送るべき操作（無ければ None）。
        ///
        case Stay({ uiState = UiState, action = Option[Todo.TodoAction] })
        ///
        /// 終了する。
        ///
        case Stop
    }

    // ───────────────────────────── 純粋（テスト対象）─────────────────────────────

    ///
    /// カーソルを 0 〜「追加」行（= タスク件数）の範囲に丸める。
    ///
    /// カーソル正規化を行うのはこの関数だけ（唯一の真実）。`handleKey` は丸めを行わない。
    ///
    pub def clampCursor(cursor: Int32, list: Todo.TodoList): Int32 =
        let addRowIndex = List.length(list);
        if (cursor < 0) 0 else if (cursor > addRowIndex) addRowIndex else cursor

    ///
    /// ESC シーケンス「ESC [ X」の X を矢印キーへ変換する。
    ///
    pub def decodeArrow(payload: Int32): Key =
        match payload {
            case 65 => Key.ArrowUp      // A
            case 66 => Key.ArrowDown    // B
            case _  => Key.Ignore       // 左右など未対応
        }

    ///
    /// 制御コードを既知の Key へ変換する。
    ///
    /// 印字可能文字（コード >= 32 かつスペース以外）は `None` を返し、`readKey` が `Printable` に包む。
    ///
    pub def decodeControl(code: Int32): Option[Key] =
        if (code == 10 or code == 13)      Some(Key.Enter)        // LF / CR
        else if (code == 32)               Some(Key.Space)
        else if (code == 8 or code == 127) Some(Key.Backspace)    // BS / DEL
        else if (code < 0)                 Some(Key.Eof)          // 入力終端
        else if (code < 32)                Some(Key.Ignore)       // その他の制御文字
        else                               None                   // 印字可能 → Printable へ

    ///
    /// キーと現在の操作状態から、次の操作状態と送るべき操作を決める。
    ///
    /// 表示は「追加行（先頭・cursor 0）→ タスク（cursor 1..件数）」の並び。タスク行 cursor は
    /// 一覧の index `cursor - 1` に対応する。
    /// **カーソルの丸めも `Todo.apply` も行わない**。カーソル正規化は controller が `clampCursor` で
    /// 1 箇所だけ行う。矢印移動は `cursor ± 1` を素のまま返す。
    ///
    pub def handleKey(key: Key, uiState: UiState): Step =
        match uiState#mode {
            case Mode.Browsing        => handleBrowsing(key, uiState)
            case Mode.Editing(buffer) => handleEditing(key, buffer, uiState)
        }

    ///
    /// ブラウジング状態でのキー処理。
    ///
    def handleBrowsing(key: Key, uiState: UiState): Step =
        match key {
            case Key.ArrowUp   => stay({ cursor = uiState#cursor - 1 | uiState }, None)
            case Key.ArrowDown => stay({ cursor = uiState#cursor + 1 | uiState }, None)
            case Key.Enter     => activate(uiState)
            case Key.Space     => activate(uiState)
            case Key.Printable(text) =>
                if (text == "q")
                    Step.Stop
                else if (text == "d" and uiState#cursor >= 1)               // タスク行のみ削除
                    stay(uiState, Some(Todo.TodoAction.DeleteTask(uiState#cursor - 1)))
                else
                    stay(uiState, None)
            case Key.Escape    => Step.Stop
            case Key.Eof       => Step.Stop
            case Key.Backspace => stay(uiState, None)
            case Key.Ignore    => stay(uiState, None)
        }

    ///
    /// ブラウジング状態での決定（Enter / Space）。先頭の追加行(0)なら入力開始、タスク行ならチェック切替を送る。
    ///
    def activate(uiState: UiState): Step =
        if (uiState#cursor == 0)
            stay({ mode = Mode.Editing("") | uiState }, None)
        else
            stay(uiState, Some(Todo.TodoAction.ToggleTask(uiState#cursor - 1)))

    ///
    /// 入力状態でのキー処理。
    ///
    def handleEditing(key: Key, buffer: String, uiState: UiState): Step =
        match key {
            case Key.Enter =>
                let trimmed = String.trim(buffer);
                if (String.isEmpty(trimmed))
                    stay({ mode = Mode.Browsing | uiState }, None)
                else
                    // 新タスクは先頭に入るので、カーソルはその位置（追加行の 1 つ下 = 1）へ
                    stay({ cursor = 1 | { mode = Mode.Browsing | uiState } },
                         Some(Todo.TodoAction.AddTask(trimmed)))
            case Key.Escape       => stay({ mode = Mode.Browsing | uiState }, None)
            case Key.Backspace    => stay({ mode = Mode.Editing(String.dropRight(1, buffer)) | uiState }, None)
            case Key.Space        => stay({ mode = Mode.Editing("${buffer} ") | uiState }, None)
            case Key.Printable(s) => stay({ mode = Mode.Editing("${buffer}${s}") | uiState }, None)
            case Key.Eof          => Step.Stop
            case Key.ArrowUp      => stay(uiState, None)   // 入力中は矢印を無視
            case Key.ArrowDown    => stay(uiState, None)
            case Key.Ignore       => stay(uiState, None)
        }

    ///
    /// `Step.Stay` を組み立てる小さなヘルパー。
    ///
    def stay(uiState: UiState, action: Option[Todo.TodoAction]): Step =
        Step.Stay({ uiState = uiState, action = action })

    // ───────────────────────────── IO（端末固有・ここに寄せる）─────────────────────────────

    ///
    /// 端末を raw(cbreak) にして `Keyboard` 効果をハンドルしながら `f` を実行し、最後に後始末する。
    ///
    /// `run { ... } with Terminal.runWithRawTerminal` の形で差し込める（`Sys.Process.runWithIO` と同様）。
    /// 後始末＝カーソル再表示（`ESC[?25h`）と `stty sane`。`</dev/tty` で制御端末を直接操作するため、
    /// JVM の標準入力の状態に依存しない。
    ///
    pub def runWithRawTerminal(f: Unit -> a \ ef): a \ (ef - Keyboard) + IO + Sys.Process.Process =
        stty("stty -icanon -echo min 1 time 0 </dev/tty");
        let reader = new InputStreamReader(System.in, StandardCharsets.UTF_8);
        let result = run {
            f()
        } with handler Keyboard {
            def readKey(resume) = resume(pollKey(reader))
        };
        println("${Character.toString(27)}[?25h");
        stty("stty sane </dev/tty");
        result

    ///
    /// 入力リーダーから 1 キー読み取る（`Keyboard` 効果の実体）。
    ///
    /// 27(ESC) なら続きを読んで矢印キーを判定し、それ以外は制御コード or 印字可能文字として扱う。
    /// UTF-8 デコードで読むため日本語などのマルチバイト文字も 1 文字として読める。
    ///
    def pollKey(reader: InputStreamReader): Key \ IO =
        let first = reader.read();
        if (first == 27)
            let second = reader.read();
            if (second == 91 or second == 79)          // '[' または 'O'
                decodeArrow(reader.read())
            else
                Key.Escape                              // 単独 ESC / 未知シーケンス
        else
            match decodeControl(first) {
                case Some(key) => key
                case None      => Key.Printable(Character.toString(first))
            }

    ///
    /// 画面を消去・カーソル非表示にしてから view を描く。
    ///
    pub def draw(uiState: UiState, list: Todo.TodoList): Unit \ IO =
        let escapeChar = Character.toString(27);
        // ?25l=カーソル非表示, 2J=画面消去, H=カーソルを左上へ
        println("${escapeChar}[?25l${escapeChar}[2J${escapeChar}[H${Renderer.view(escapeChar, uiState, list)}")

    ///
    /// 端末の入力モードを切り替える（cbreak の有効化・無効化）。
    ///
    def stty(command: String): Unit \ Sys.Process.Process =
        match Sys.Process.exec("sh", "-c" :: command :: Nil) {
            case Ok(handle) => let _ = Sys.Process.waitFor(handle); ()
            case Err(_)     => ()
        }

}
