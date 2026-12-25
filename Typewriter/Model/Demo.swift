import Foundation

/// A sample letter, for the `-demo` launch argument and the render tools.
enum Demo {
    static let english = """
    A LETTER TO WHOEVER FINDS THIS

    Dear stranger,

    This page was typed one key at a time. Every letter landed with a small, solid thunk, and the carriage jumped one space to the left, patient as a metronome.

    Near the end of each line a bell rang: a bright little ding that means finish your word, then reach for the return. I like that warning. It is the only machine I own that tells me, kindly, that I am running out of room.

    There is no undo here, only correction tape and the nerve to keep going. Mistakes stay a little visible. So do the good sentences.

    Yours, from the other side of the platen,
    B.
    """

    static let chinese = """
    写给未来的你

    你好：

    这一页是一个键一个键敲出来的。每按下一个键，就是“咚”的一声，滑架往左跳一格，像节拍器一样耐心。

    快到行尾的时候，铃会“叮”地响一下，提醒你：把这个词写完，然后推回滑架。纸一行一行往上卷，写过的字就留在那里，改不掉，也不想改。

    祝好，
    一台打字机
    """

    static func manuscript(_ text: String, format: PageFormat = PageFormat()) -> Manuscript {
        var m = Manuscript()
        m.format = format
        m.machineSeed = 0x1957
        m.strokes = text.map { Stroke(c: String($0)) }
        return m
    }
}
