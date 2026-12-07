import CoreGraphics
import Foundation

/// Authentic 1981 Arcade / 1983 BBC Micro 8-bit pixel sprite set (`bbc_*`) for Killer Gorilla.
/// All sprites are rendered with antialiasing disabled onto integer pixel grids so `BBC MICRO`
/// and `ARCADE CRT` display crisp, faithful coin-op pixel art.
extension Art {

    static func drawPixelGrid(_ ctx: CGContext, rows: [String], palette: [Character: CGColor], pixelSize: CGFloat) {
        ctx.saveGState()
        ctx.setAllowsAntialiasing(false)
        ctx.setShouldAntialias(false)
        ctx.interpolationQuality = .none
        let h = rows.count
        for (ry, row) in rows.enumerated() {
            let y = CGFloat(h - 1 - ry) * pixelSize
            var rx = 0
            for ch in row {
                if let col = palette[ch] {
                    ctx.setFillColor(col)
                    ctx.fill(CGRect(x: CGFloat(rx) * pixelSize, y: y, width: pixelSize, height: pixelSize))
                }
                rx += 1
            }
        }
        ctx.restoreGState()
    }

    static func registerRetro(_ add: Add) {
        // Shared retro colors
        let red     = rgb(0.98, 0.14, 0.14)
        let darkRed = rgb(0.68, 0.06, 0.08)
        let blue    = rgb(0.14, 0.36, 0.98)
        let cyan    = rgb(0.24, 0.92, 1.00)
        let yellow  = rgb(1.00, 0.90, 0.14)
        let orange  = rgb(0.98, 0.48, 0.06)
        let brown   = rgb(0.56, 0.22, 0.06)
        let darkBrn = rgb(0.34, 0.12, 0.03)
        let tan     = rgb(0.98, 0.72, 0.48)
        let tanSh   = rgb(0.84, 0.54, 0.34)
        let pink    = rgb(1.00, 0.26, 0.68)
        let magenta = rgb(0.80, 0.08, 0.48)
        let white   = rgb(1.00, 1.00, 1.00)
        let gray    = rgb(0.64, 0.68, 0.74)
        let darkGry = rgb(0.32, 0.36, 0.42)
        let black   = rgb(0.04, 0.04, 0.05)

        // MARK: - Gorilla (32x26 @ 6x = 192x156)
        let gPal: [Character: CGColor] = [
            "B": brown, "D": darkBrn, "R": orange, "T": tan, "S": tanSh,
            "W": white, "K": black, "Y": yellow, "C": cyan
        ]

        let gIdle = [
            "............BBBBBBBB............",
            "..........BBBBBBBBBBBB..........",
            ".........BBBBTTTTTTBBBB.........",
            "........BBBTTKWWWWKTTBBB........",
            "........BBBTTTTTTTTTTBBB........",
            "........BBTTTTTTTTTTTTBB........",
            "........BBTTKKTTTTKKTTBB........",
            ".......BBBBTTWWWWWWTTBBBB.......",
            ".....BBBBBBTTTTTTTTTTBBBBBB.....",
            "...BBBBBBBBBBBBBBBBBBBBBBBBBB...",
            "..BBBBBRRBBBBTTTTTTBBBBRRBBBBB..",
            ".BBBBBBRRBBBTTTTTTTTBBBRRBBBBBB.",
            ".BBBBBBBBBBBTTTTTTTTBBBBBBBBBBB.",
            "BBBBBB..BBBBTTTTTTTTBBBB..BBBBBB",
            "BBBBBB..BBBBTTTTTTTTBBBB..BBBBBB",
            "BBBBBB..BBBBBTTTTTTBBBBB..BBBBBB",
            "BBBBBB...BBBBBBBBBBBBBB...BBBBBB",
            "BBBBB....BBBBBBBBBBBBBB....BBBBB",
            "BBBBB....BBBBBB..BBBBBB....BBBBB",
            "TTTTT....BBBBB....BBBBB....TTTTT",
            "TTTTT...BBBBBB....BBBBBB...TTTTT",
            ".TTT....BBBBB......BBBBB....TTT.",
            "........TTTT........TTTT........",
            ".......TTTTTT......TTTTTT.......",
            ".......TTTTTT......TTTTTT.......",
            "................................"
        ]
        add("bbc_gorillaIdle", 192, 156, nil) { drawPixelGrid($0, rows: gIdle, palette: gPal, pixelSize: 6) }

        let gChest0 = [
            "..........................BBBB..",
            ".........................BBBBBB.",
            "............BBBBBBBB.....TTTTTT.",
            "..........BBBBBBBBBBBB...TTTTT..",
            ".........BBBBTTTTTTBBBB..BBBBB..",
            "........BBBTTKWWWWKTTBBB.BBBB...",
            "........BBBTTTTTTTTTTBBBBBBBB...",
            "........BBTTTTTTTTTTTTBBBBBB....",
            "........BBTTTKKKKKKTTTBBBB......",
            ".......BBBBTTWWWWWWTTBBBB.......",
            ".....BBBBBBTTTTTTTTTTBBBB.......",
            "...BBBBBBBBBBBBBBBBBBBBBB.......",
            "..BBBBBBBBBBTTTTBBBBBBB.........",
            ".BBBBBBB.BBBTTTTTTBBBBB.........",
            "BBBBBB...BBTTTTTTBBBBBB.........",
            "BBBBBB..BBBTTTTTTTTBBBB.........",
            "BBBBBBBBBBBBTTTTTTBBBBB.........",
            "BBBBBBBBBBBBBBBBBBBBBBB.........",
            "....TTTT..BBBBBBBBBBBB..........",
            "....TTTT..BBBBB..BBBBBB.........",
            ".........BBBBBB...BBBBBB........",
            ".........BBBBB.....BBBBB........",
            "........TTTT........TTTT........",
            ".......TTTTTT......TTTTTT.......",
            ".......TTTTTT......TTTTTT.......",
            "................................"
        ]
        let gChest1 = gChest0.map { String($0.reversed()) }
        add("bbc_gorillaChest0", 192, 156, nil) { drawPixelGrid($0, rows: gChest0, palette: gPal, pixelSize: 6) }
        add("bbc_gorillaChest1", 192, 156, nil) { drawPixelGrid($0, rows: gChest1, palette: gPal, pixelSize: 6) }

        let gGrab = [
            "................................",
            "..........BBBBBBBB..............",
            "........BBBBBBBBBBBB............",
            ".......BBBBTTTTTTBBBB...........",
            "......BBBTTKWWWWKTTBBB..........",
            "......BBBTTTTTTTTTTBBB..........",
            "......BBTTTTTTTTTTTTBB..........",
            "......BBTTTKKKKKKTTTBB..........",
            ".....BBBBTTWWWWWWTTBBBB.........",
            "...BBBBBBTTTTTTTTTTBBBBBB.......",
            "..BBBBBBBBBBBBBBBBBBBBBBBB......",
            ".BBBBBBBBBBBTTTTTTBBBBBBBBB.....",
            "BBBBBB..BBBBTTTTTTBBBB.BBBBBB...",
            "BBBBBB..BBBBTTTTTTBBBB..BBBBBB..",
            "BBBBBB...BBBBTTTTBBBB....BBBBBB.",
            "BBBBBB...BBBBBBBBBBBB....TTTTTT.",
            "TTTT..RRRRRRRRRRRR..BBBB.TTTTT..",
            "TTTT.RRRRRRRRRRRRRR.BBBB........",
            "....RRRDDDDDDDDDDRRR.BBBB.......",
            "....RRRRRRRRRRRRRRRR.BBBBB......",
            "....RRRRDDDDDDDDDRRR..TTTT......",
            "....RRRRRRRRRRRRRRRR..TTTTTT....",
            ".....RRRRDDDDDDRRRR...TTTTTT....",
            "......RRRRRRRRRRRR..............",
            "................................",
            "................................"
        ]
        add("bbc_gorillaGrab", 192, 156, nil) { drawPixelGrid($0, rows: gGrab, palette: gPal, pixelSize: 6) }

        let gThrow = [
            "................................",
            "............BBBBBBBB............",
            "..........BBBBBBBBBBBB..........",
            ".........BBBBTTTTTTBBBB.........",
            "........BBBTTKWWWWKTTBBB........",
            "........BBBTTTTTTTTTTBBB........",
            "........BBTTTTTTTTTTTTBB........",
            "........BBTTTKKKKKKTTTBB........",
            ".......BBBBTTWWWWWWTTBBBB.......",
            ".....BBBBBBTTTTTTTTTTBBBBBBBB...",
            "...BBBBBBBBBBBBBBBBBBBBBBBBBBBB.",
            "..BBBBBBBBBTTTTTTBBBBBBBBBBBBBBB",
            ".BBBBBBB..BBTTTTTTBBBB......TTTT",
            "BBBBBB....BBTTTTTTTTBBB.....TTTT",
            "TTTTT.....BBBTTTTTTBBBB.........",
            "TTTT......BBBBBBBBBBBB..........",
            "..........BBBBBBBBBBBB..........",
            ".........BBBBBB..BBBBBB.........",
            "........BBBBBB....BBBBBB........",
            "........BBBBB......BBBBB........",
            ".......TTTTT........TTTTT.......",
            "......TTTTTT........TTTTTT......",
            "......TTTTTT........TTTTTT......",
            "................................",
            "................................",
            "................................"
        ]
        add("bbc_gorillaThrow", 192, 156, nil) { drawPixelGrid($0, rows: gThrow, palette: gPal, pixelSize: 6) }

        let gFall = [
            ".......TTTTTT......TTTTTT.......",
            ".......TTTTTT......TTTTTT.......",
            "........TTTT........TTTT........",
            ".TTT....BBBBB......BBBBB....TTT.",
            "TTTTT...BBBBBB....BBBBBB...TTTTT",
            "TTTTT....BBBBB....BBBBB....TTTTT",
            "BBBBB....BBBBBBBBBBBBBB....BBBBB",
            "BBBBBB...BBBBBBBBBBBBBB...BBBBBB",
            "BBBBBB..BBBBBTTTTTTBBBBB..BBBBBB",
            "BBBBBB..BBBBTTTTTTTTBBBB..BBBBBB",
            "BBBBBBBBBBBBTTTTTTTTBBBBBBBBBBBB",
            ".BBBBBBBBBBBTTTTTTTTBBBBBBBBBBB.",
            "..BBBBBBBBBBTTTTTTTBBBBBBBBBBB..",
            "...BBBBBBBBBBBBBBBBBBBBBBBBBB...",
            ".....BBBBBBTTTTTTTTTTBBBBBB.....",
            ".......BBBBTTWWWWWWTTBBBB.......",
            "........BBTTTKKKKKKTTTBB........",
            "........BBTTTTTTTTTTTTBB........",
            "........BBBTTTTTTTTTTBBB........",
            "........BBBTTKWWWWKTTBBB........",
            ".........BBBBTTTTTTBBBB.........",
            "..........BBBBBBBBBBBB..........",
            "............BBBBBBBB............",
            "................................",
            "................................",
            "................................"
        ]
        add("bbc_gorillaFall", 192, 156, nil) { drawPixelGrid($0, rows: gFall, palette: gPal, pixelSize: 6) }

        let gKO = [
            "....YY........YY........YY......",
            "...YYYY......YYYY......YYYY.....",
            "....YY........YY........YY......",
            ".......TTTTTT......TTTTTT.......",
            "........TTTT........TTTT........",
            ".TTT....BBBBB......BBBBB....TTT.",
            "TTTTT...BBBBBB....BBBBBB...TTTTT",
            "BBBBB....BBBBBBBBBBBBBB....BBBBB",
            "BBBBBB..BBBBBTTTTTTBBBBB..BBBBBB",
            "BBBBBB..BBBBTTTTTTTTBBBB..BBBBBB",
            "BBBBBBBBBBBBTTTTTTTTBBBBBBBBBBBB",
            "..BBBBBBBBBBTTTTTTTTBBBBBBBBBB..",
            "...BBBBBBBBBBBBBBBBBBBBBBBBBB...",
            ".....BBBBBBTTTTTTTTTTBBBBBB.....",
            ".......BBBBTTWWWWWWTTBBBB.......",
            "........BBTTKKTTTTKKTTBB........",
            "........BBTTTTTTTTTTTTBB........",
            "........BBBTTKWWTTKWTBBB........",
            "........BBBTTKWWTKKWTBBB........",
            ".........BBBBTTTTTTBBBB.........",
            "..........BBBBBBBBBBBB..........",
            "............BBBBBBBB............",
            "................................",
            "................................",
            "................................",
            "................................"
        ]
        add("bbc_gorillaKO", 192, 156, nil) { drawPixelGrid($0, rows: gKO, palette: gPal, pixelSize: 6) }

        // MARK: - Hero / Jumpman (16x16 @ 8x = 128x128)
        let hPal: [Character: CGColor] = [
            "R": red, "B": blue, "S": tan, "H": brown, "Y": yellow, "W": white, "M": orange, "G": cyan, "K": black
        ]

        let hIdle = [
            "....RRRRRR......",
            "...RRRRRRRRR....",
            "...HHHSSHS......",
            "..HSHSSSHSSS....",
            "..HSHHSSSHHHH...",
            "..HHSSSSHHHH....",
            "....SSSSSSS.....",
            "...BBRBBBRBB....",
            "..BBBRBBBRBBB...",
            ".BBBBBBRBBBBBB..",
            ".WWBRRYRRRYRWW..",
            ".WW.RRRRRRR.WW..",
            "....RRR.RRR.....",
            "...HHH...HHH....",
            "..HHHH...HHHH...",
            "................"
        ]
        let hWalk0 = [
            "....RRRRRR......",
            "...RRRRRRRRR....",
            "...HHHSSHS......",
            "..HSHSSSHSSS....",
            "..HSHHSSSHHHH...",
            "..HHSSSSHHHH....",
            "....SSSSSSS.....",
            "...BBRBBB.......",
            "..BBBBRBBBBBB...",
            ".BBBBBBRBBBWW...",
            ".WW.BRRYRRR.....",
            "....RRRRRRRR....",
            "...RRRR..RRRR...",
            "..HHH.....HHH...",
            ".HHHH......HHHH.",
            "................"
        ]
        let hWalk1 = [
            "....RRRRRR......",
            "...RRRRRRRRR....",
            "...HHHSSHS......",
            "..HSHSSSHSSS....",
            "..HSHHSSSHHHH...",
            "..HHSSSSHHHH....",
            "....SSSSSSS.....",
            "....BBBRBB......",
            "...BBBRBBBB.....",
            "..BBBRRYRRBB....",
            "..WW.RRRRR.WW...",
            "....RRRRRRR.....",
            "....RRRRRRR.....",
            "....HHH.HHH.....",
            "...HHHH..HHH....",
            "................"
        ]
        let hJump = [
            "..........WW....",
            "....RRRRRRWW....",
            "...RRRRRRRRRBB..",
            "...HHHSSHSBBBB..",
            "..HSHSSSHSSSBB..",
            "..HSHHSSSHHHH...",
            "..HHSSSSHHHH....",
            "....SSSSSSS.....",
            "..BBBBRRRRR.....",
            ".WWBBBRRYRRR....",
            "....RRRRRRRR....",
            "....RRRRRRRRR...",
            "..HHH....RRRR...",
            ".HHHH.....HHH...",
            "..........HHH...",
            "................"
        ]
        let hClimb0 = [
            ".....RRRRRR.....",
            ".WW.RRRRRRRR....",
            ".BB.HHHHHHHH....",
            "..BBHHHHHHHH....",
            "....HHHHHHHH....",
            "....RRRRRRRR....",
            "...BBBRRRRBBB...",
            "...BBRRRRRRBB...",
            ".....RRRRRR.WW..",
            ".....RRRRRR.....",
            "....RRR..RRR....",
            "...HHH....HHH...",
            "...HHH..........",
            "................",
            "................",
            "................"
        ]
        let hClimb1 = hClimb0.map { String($0.reversed()) }
        let hHit = [
            "....RRRRRR......",
            "...RRRRRRRRR....",
            "...HHHSSHS......",
            "..HSHSSSHSSS....",
            "..HHSSSSHHHH....",
            "....SSSSSSS.....",
            ".WW.BBRBBBR.WW..",
            "..BBBBRRRRBBB...",
            "....RRRRRRRR....",
            "...RRR....RRR...",
            "..HHH......HHH..",
            "................",
            "................",
            "................",
            "................",
            "................"
        ]
        add("bbc_heroIdle",   128, 128, nil) { drawPixelGrid($0, rows: hIdle,   palette: hPal, pixelSize: 8) }
        add("bbc_heroWalk0",  128, 128, nil) { drawPixelGrid($0, rows: hWalk0,  palette: hPal, pixelSize: 8) }
        add("bbc_heroWalk1",  128, 128, nil) { drawPixelGrid($0, rows: hWalk1,  palette: hPal, pixelSize: 8) }
        add("bbc_heroJump",   128, 128, nil) { drawPixelGrid($0, rows: hJump,   palette: hPal, pixelSize: 8) }
        add("bbc_heroClimb0", 128, 128, nil) { drawPixelGrid($0, rows: hClimb0, palette: hPal, pixelSize: 8) }
        add("bbc_heroClimb1", 128, 128, nil) { drawPixelGrid($0, rows: hClimb1, palette: hPal, pixelSize: 8) }
        add("bbc_heroHit",    128, 128, nil) { drawPixelGrid($0, rows: hHit,    palette: hPal, pixelSize: 8) }

        // Hero Hammer Poses (24x20 @ 8x = 192x160)
        let hHammerUp = [
            "......WWWWWW............",
            ".....GGGGGGGG...........",
            ".....GGGGGGGG...........",
            "......WWWWWW............",
            "........MM..............",
            ".......WMMW.............",
            "......BRRRRRR...........",
            "....BRRRRRRRRR..........",
            "....B.HHHSSHS...........",
            "...BBHSHSSSHSSS.........",
            ".....HSHHSSSHHHH........",
            ".....HHSSSSHHHH.........",
            ".......SSSSSSS..........",
            "......BBRRRRBB..........",
            ".....BBBRRYRRBB.........",
            ".....BBRRRRRRBB.........",
            "......RRRR.RRRR.........",
            ".....HHH....HHH.........",
            "....HHHH....HHHH........",
            "........................"
        ]
        let hHammerDown = [
            "........................",
            "........................",
            "........................",
            "......RRRRRR............",
            ".....RRRRRRRRR..........",
            ".....HHHSSHS............",
            "....HSHSSSHSSS.....WWWW.",
            "....HSHHSSSHHHH...GGGGGG",
            "....HHSSSSHHHH....GGGGGG",
            "......SSSSSSS.....GGGGGG",
            ".....BBRBBBB......GGGGGG",
            "....BBBRRBBBBMMMMMMWWWW.",
            "...BBBRRYRRRWW..........",
            "......RRRRRRR...........",
            ".....RRRR..RRRR.........",
            "....HHH.....HHH.........",
            "...HHHH......HHHH.......",
            "........................",
            "........................",
            "........................"
        ]
        add("bbc_heroHammerUp",   192, 160, nil) { drawPixelGrid($0, rows: hHammerUp,   palette: hPal, pixelSize: 8) }
        add("bbc_heroHammerDown", 192, 160, nil) { drawPixelGrid($0, rows: hHammerDown, palette: hPal, pixelSize: 8) }

        // MARK: - Damsel / Pauline (16x22 @ 8x = 128x176) & HELP! Callout (32x12 @ 6x = 192x72)
        let dPal: [Character: CGColor] = ["Y": yellow, "O": orange, "S": tan, "P": pink, "D": magenta, "W": white, "K": black]
        let damsel0 = [
            ".....YYYYYY.....",
            "....YYYYYYYY....",
            "...YYYSSSSYYY...",
            "...YYSSKSSKYY...",
            "...YYSSSSSSSS...",
            "....OSSSSSSO....",
            ".....SSSSSS.....",
            "..SS.PPPPPP.....",
            ".SS..PPPPPP..SS.",
            ".SS.PPPPPPPPSS..",
            "....WWWWWWWW....",
            "....PPPPPPPP....",
            "...PPPPDPPPPP...",
            "...PPPDDDPPPP...",
            "..PPPPDDDPPPPP..",
            "..PPPDDDDDPPPP..",
            "..PPPPPPPPPPPP..",
            ".....SS..SS.....",
            ".....SS..SS.....",
            "....PPP..PPP....",
            "...PPPP..PPPP...",
            "................"
        ]
        let damsel1 = [
            ".....YYYYYY.....",
            "....YYYYYYYY....",
            "...YYYSSSSYYY...",
            "...YYSSKSSKYY...",
            "...YYSSSSSSSS...",
            "....OSSSSSSO....",
            ".....SSSSSS.....",
            ".....PPPPPP.SS..",
            ".SS..PPPPPP..SS.",
            "..SSPPPPPPPPSS..",
            "....WWWWWWWW....",
            "....PPPPPPPP....",
            "...PPPPDPPPPP...",
            "...PPPDDDPPPP...",
            "..PPPPDDDPPPPP..",
            "..PPPDDDDDPPPP..",
            "..PPPPPPPPPPPP..",
            ".....SS..SS.....",
            ".....SS..SS.....",
            "....PPP..PPP....",
            "...PPPP..PPPP...",
            "................"
        ]
        add("bbc_damsel0", 128, 176, nil) { drawPixelGrid($0, rows: damsel0, palette: dPal, pixelSize: 8) }
        add("bbc_damsel1", 128, 176, nil) { drawPixelGrid($0, rows: damsel1, palette: dPal, pixelSize: 8) }

        let helpGrid = [
            "..................................",
            ".WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW.",
            ".WKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKW.",
            ".WK..CC..CC.CCCCC.CC...CCCC..CCKW.",
            ".WK..CC..CC.CC....CC...CC.CC.CCKW.",
            ".WK..CCCCCC.CCCC..CC...CCCC..CCKW.",
            ".WK..CC..CC.CC....CC...CC......KW.",
            ".WK..CC..CC.CCCCC.CCCC.CC....CCKW.",
            ".WK............................KW.",
            ".WKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKW.",
            "..WWWWWWWWWWWWWWWWWWWWWWWWWWWWWW..",
            ".................................."
        ]
        add("bbc_helpCallout", 204, 72, nil) {
            drawPixelGrid($0, rows: helpGrid, palette: ["W": cyan, "C": white, "K": black], pixelSize: 6)
        }

        // MARK: - Stage Structures
        let girderGrid = [
            "WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW",
            "WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW",
            "WW............WWWW............WW",
            ".WW..........WW..WW..........WW.",
            "..WW........WW....WW........WW..",
            "...WW......WW......WW......WW...",
            "WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW",
            "WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW"
        ]
        add("bbc_girderTile", 128, 32, nil) {
            drawPixelGrid($0, rows: girderGrid, palette: ["W": white], pixelSize: 4)
        }

        let convGrid = [
            "WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW",
            "WWWW..WWWW..WWWW..WWWW..WWWW..WW",
            ".GGGGGGGGGGGGGGGGGGGGGGGGGGGGGG.",
            ".GG.YYYY.GG.YYYY.GG.YYYY.GG.YYY.",
            ".GGGGGGGGGGGGGGGGGGGGGGGGGGGGGG.",
            "WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW",
            "WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW",
            "................................"
        ]
        add("bbc_conveyorTile", 128, 32, nil) {
            drawPixelGrid($0, rows: convGrid, palette: ["W": white, "G": gray, "Y": yellow], pixelSize: 4)
        }

        let rollerGrid = [
            "....GGGG....",
            "..GGGGGGGG..",
            ".GGGWWWWGGG.",
            ".GGWWYYWWGG.",
            "GGGWYYYYWGGG",
            "GGGWYYYYWGGG",
            "GGGWYYYYWGGG",
            "GGGWYYYYWGGG",
            ".GGWWYYWWGG.",
            ".GGGWWWWGGG.",
            "..GGGGGGGG..",
            "....GGGG...."
        ]
        add("bbc_conveyorRoller", 72, 72, nil) {
            drawPixelGrid($0, rows: rollerGrid, palette: ["G": gray, "W": white, "Y": yellow], pixelSize: 6)
        }

        let ladGrid = [
            "..WW........WW..",
            "..WW........WW..",
            "..WWWWWWWWWWWW..",
            "..WW........WW..",
            "..WW........WW..",
            "..WW........WW..",
            "..WWWWWWWWWWWW..",
            "..WW........WW..",
            "..WW........WW..",
            "..WW........WW..",
            "..WWWWWWWWWWWW..",
            "..WW........WW..",
            "..WW........WW..",
            "..WW........WW..",
            "..WWWWWWWWWWWW..",
            "..WW........WW.."
        ]
        let ladTopGrid = [
            "..WW........WW..",
            "..WWWWWWWWWWWW..",
            "..WW........WW..",
            "..WW........WW..",
            "..WWWWWWWWWWWW..",
            "..WW........WW..",
            "..WW........WW..",
            "..WW............",
            "..WW............",
            "................",
            "................",
            "................"
        ]
        let ladBotGrid = [
            "................",
            "................",
            "................",
            "............WW..",
            "............WW..",
            "..WW........WW..",
            "..WW........WW..",
            "..WWWWWWWWWWWW..",
            "..WW........WW..",
            "..WW........WW..",
            "..WWWWWWWWWWWW..",
            "..WW........WW.."
        ]
        add("bbc_ladderSeg",       96, 96, nil) { drawPixelGrid($0, rows: ladGrid,    palette: ["W": white], pixelSize: 6) }
        add("bbc_ladderBrokenTop", 96, 72, nil) { drawPixelGrid($0, rows: ladTopGrid, palette: ["W": white], pixelSize: 6) }
        add("bbc_ladderBrokenBot", 96, 72, nil) { drawPixelGrid($0, rows: ladBotGrid, palette: ["W": white], pixelSize: 6) }

        let elevGrid = [
            "WWWWWWWWWWWWWWWWWWWWWWWWWWWW",
            "YYYYKKKYYYYKKKYYYYKKKYYYYKKK",
            "YYKKKYYYYKKKYYYYKKKYYYYKKKYY",
            "YYYYKKKYYYYKKKYYYYKKKYYYYKKK",
            "GGGGGGGGGGGGGGGGGGGGGGGGGGGG",
            "............................",
            "............................",
            "............................"
        ]
        add("bbc_elevatorDeck", 112, 32, nil) {
            drawPixelGrid($0, rows: elevGrid, palette: ["W": white, "Y": yellow, "K": black, "G": gray], pixelSize: 4)
        }

        let pulleyGrid = [
            "....WWWWWW....",
            "..WWGGGGGGWW..",
            ".WGKKKKKKKKGW.",
            ".GKGGGGGGGGKG.",
            "WGKGGYYYYGGKGW",
            "WGKGYWWWWYGKGW",
            "WGKGYWWWWYGKGW",
            "WGKGGYYYYGGKGW",
            ".GKGGGGGGGGKG.",
            ".WGKKKKKKKKGW.",
            "..WWGGGGGGWW..",
            "....WWWWWW....",
            "..............",
            ".............."
        ]
        add("bbc_pulleyWheel", 84, 84, nil) {
            drawPixelGrid($0, rows: pulleyGrid, palette: ["W": white, "G": gray, "K": black, "Y": yellow], pixelSize: 6)
        }

        // MARK: - Oil Drum, Furnace & Stacks
        let oilGrid = [
            ".CCCCCCCCCCCCCC.",
            ".BBBBBBBBBBBBBB.",
            "CCBBBBBBBBBBBBCC",
            ".BBBBBBBBBBBBBB.",
            ".BBBBBBBBBBBBBB.",
            ".BBBBBBBBBBBBBB.",
            "CCBBBBBBBBBBBBCC",
            ".BYYYYYYYYYYYYB.",
            ".BYKKYYKKYKYKYB.",
            ".BYK.KY.KYKY.YB.",
            ".BYK.KY.KYKY.YB.",
            ".BYKKYYKKYKKKYB.",
            ".BYYYYYYYYYYYYB.",
            "CCBBBBBBBBBBBBCC",
            ".BBBBBBBBBBBBBB.",
            ".BBBBBBBBBBBBBB.",
            ".BBBBBBBBBBBBBB.",
            ".BBBBBBBBBBBBBB.",
            "CCBBBBBBBBBBBBCC",
            ".BBBBBBBBBBBBBB."
        ]
        add("bbc_oilDrum", 96, 120, nil) {
            drawPixelGrid($0, rows: oilGrid, palette: ["B": blue, "C": cyan, "Y": yellow, "K": orange], pixelSize: 6)
        }

        let furnaceGrid = [
            "......GGGGGGGG......",
            "....GGGGGGGGGGGG....",
            "...GGGGGDDDDGGGGG...",
            "..GGGDDDDDDDDDDGGG..",
            "..GGDDDDDDDDDDDDGG..",
            ".GGDDDDDDDDDDDDDDGG.",
            ".GGDDKKKKKKKKKKDDGG.",
            ".GGDKYYYYYYYYYYKDGG.",
            ".GGDKYYOOKKOOKYKDGG.",
            ".GGDKYOOKKKKOOKKDGG.",
            ".GGDKOORRRRRROOKDGG.",
            ".GGDKORRRRRRRRRODGG.",
            ".GGDKOKRRRRRRKOKDGG.",
            ".GGDKOKRRRRRRKOKDGG.",
            ".GGDKOKRRRRRRKOKDGG.",
            ".GGDKOKKKKKKKKOKDGG.",
            ".GGGGGGGGGGGGGGGGGG.",
            "GGGGGGGGGGGGGGGGGGGG",
            "....................",
            "...................."
        ]
        add("bbc_furnace", 120, 120, nil) {
            drawPixelGrid($0, rows: furnaceGrid, palette: ["G": gray, "D": darkGry, "K": black, "Y": yellow, "O": orange, "R": red], pixelSize: 6)
        }

        let flame0 = [
            ".......YY.......",
            "......YYYY......",
            "....YYROOR......",
            "...YYRRRRRO.....",
            "...RRRRYYRRR....",
            "..RRROYYYYORR...",
            "..RROYYYYYYORR..",
            ".RRROYYYYYYORRR.",
            ".RRROYYYYYYORRR.",
            ".RRRROYYYYORRRR.",
            "..RRRRRRRRRRRR..",
            "..RRRRRRRRRRRR..",
            "...RRRRRRRRRR...",
            "....RRRRRRRR....",
            "................",
            "................"
        ]
        let flame1 = flame0.map { String($0.reversed()) }
        add("bbc_oilFlame0", 96, 96, nil) { drawPixelGrid($0, rows: flame0, palette: ["Y": yellow, "O": orange, "R": red], pixelSize: 6) }
        add("bbc_oilFlame1", 96, 96, nil) { drawPixelGrid($0, rows: flame1, palette: ["Y": yellow, "O": orange, "R": red], pixelSize: 6) }

        let stackGrid = [
            ".OOOOOOOO..OOOOOOOO.",
            ".ORRRRRRO..ORRRRRRO.",
            ".CCCCCCCC..CCCCCCCC.",
            ".ORRRRRRO..ORRRRRRO.",
            ".ORRRRRRO..ORRRRRRO.",
            ".CCCCCCCC..CCCCCCCC.",
            ".ORRRRRRO..ORRRRRRO.",
            ".ORRRRRRO..ORRRRRRO.",
            ".OOOOOOOO..OOOOOOOO.",
            "....................",
            ".OOOOOOOO..OOOOOOOO.",
            ".ORRRRRRO..ORRRRRRO.",
            ".CCCCCCCC..CCCCCCCC.",
            ".ORRRRRRO..ORRRRRRO.",
            ".ORRRRRRO..ORRRRRRO.",
            ".CCCCCCCC..CCCCCCCC.",
            ".ORRRRRRO..ORRRRRRO.",
            ".ORRRRRRO..ORRRRRRO.",
            ".OOOOOOOO..OOOOOOOO.",
            "...................."
        ]
        add("bbc_barrelStack", 120, 120, nil) {
            drawPixelGrid($0, rows: stackGrid, palette: ["O": orange, "R": brown, "C": cyan], pixelSize: 6)
        }

        // MARK: - Barrels, Fireballs, Springs, Pie Tubs & Pickups
        let bRoll = [
            "....OOOOOO....",
            "..OORRRRRROO..",
            ".ORRRWWWWWRRO.",
            ".ORWWRRRRWWRO.",
            "ORRWWRYYRWWWR.",
            "ORRRRYYYYRRRRO",
            "ORRRRYYYYRRRRO",
            "ORRWWRYYRWWWR.",
            ".ORWWRRRRWWRO.",
            ".ORRRWWWWWRRO.",
            "..OORRRRRROO..",
            "....OOOOOO....",
            "..............",
            ".............."
        ]
        let bBlueRoll = bRoll.map { $0.replacingOccurrences(of: "O", with: "C").replacingOccurrences(of: "R", with: "B") }
        let bDrop = [
            "...CCCCCCCCCC...",
            ".CCOOOOOOOOOOCC.",
            "COORRRRRRRRRROOC",
            "COORRRRRRRRRROOC",
            ".CCCCCCCCCCCCCC.",
            "COORRRRRRRRRROOC",
            "COORRRRRRRRRROOC",
            ".CCCCCCCCCCCCCC.",
            "COORRRRRRRRRROOC",
            ".CCOOOOOOOOOOCC.",
            "...CCCCCCCCCC...",
            "................"
        ]
        let bBlueDrop = bDrop.map { $0.replacingOccurrences(of: "O", with: "C").replacingOccurrences(of: "R", with: "B").replacingOccurrences(of: "C", with: "W") }
        add("bbc_barrelRoll",     84, 84, nil) { drawPixelGrid($0, rows: bRoll,     palette: ["O": orange, "R": brown, "W": white, "Y": yellow], pixelSize: 6) }
        add("bbc_barrelBlueRoll", 84, 84, nil) { drawPixelGrid($0, rows: bBlueRoll, palette: ["C": cyan, "B": blue, "W": white, "Y": yellow], pixelSize: 6) }
        add("bbc_barrelDrop",     96, 72, nil) { drawPixelGrid($0, rows: bDrop,     palette: ["O": orange, "R": brown, "C": gray], pixelSize: 6) }
        add("bbc_barrelBlueDrop", 96, 72, nil) { drawPixelGrid($0, rows: bBlueDrop, palette: ["C": cyan, "B": blue, "W": white], pixelSize: 6) }

        let fb0 = [
            ".......RR.......",
            "......RRRR......",
            "....RRRRRRRR....",
            "...RRRRYYRRRR...",
            "..RRRYYYYYYRRR..",
            "..RRYYWWWWYYRR..",
            ".RRYWWKWWKWWYRR.",
            ".RRYWWKWWKWWYRR.",
            ".RRYYWWWWWWYYRR.",
            ".RRRRYYYYYYRRRR.",
            "..RRRRRRRRRRRR..",
            "..RRRR.RR.RRRR..",
            "...RR..RR..RR...",
            "................",
            "................",
            "................"
        ]
        let fb1 = [
            ".....RR..RR.....",
            "....RRRRRRRR....",
            "...RRRRRRRRRR...",
            "..RRRRRYYRRRRR..",
            "..RRRYYYYYYRRR..",
            ".RRRYYWWWWYYRRR.",
            ".RRYWWKWWKWWYRR.",
            ".RRYWWKWWKWWYRR.",
            ".RRYYWWWWWWYYRR.",
            "..RRRYYYYYYRRR..",
            "..RRRRRRRRRRRR..",
            "...RRRR..RRRR...",
            "....RR....RR....",
            "................",
            "................",
            "................"
        ]
        add("bbc_fireball0", 96, 96, nil) { drawPixelGrid($0, rows: fb0, palette: ["R": red, "Y": yellow, "W": white, "K": black], pixelSize: 6) }
        add("bbc_fireball1", 96, 96, nil) { drawPixelGrid($0, rows: fb1, palette: ["R": red, "Y": yellow, "W": white, "K": black], pixelSize: 6) }

        let sprOpen = [
            "..YYYYYYYYYY..",
            "..OOOOOOOOOO..",
            "....WW........",
            "......WWWW....",
            "........WW....",
            "....WWWW......",
            "..WW..........",
            "....WWWW......",
            "........WW....",
            "....WWWW......",
            "..WW..........",
            "....WWWW......",
            "........WW....",
            "..YYYYYYYYYY..",
            "..OOOOOOOOOO..",
            ".............."
        ]
        let sprComp = [
            "..............",
            "..............",
            "..............",
            "..............",
            "..YYYYYYYYYY..",
            "..OOOOOOOOOO..",
            "...WWWWWWWW...",
            "....WWWWWW....",
            "...WWWWWWWW...",
            "....WWWWWW....",
            "...WWWWWWWW...",
            "..YYYYYYYYYY..",
            "..OOOOOOOOOO..",
            "..............",
            "..............",
            ".............."
        ]
        add("bbc_springOpen", 84, 96, nil) { drawPixelGrid($0, rows: sprOpen, palette: ["Y": yellow, "O": orange, "W": white], pixelSize: 6) }
        add("bbc_springComp", 84, 96, nil) { drawPixelGrid($0, rows: sprComp, palette: ["Y": yellow, "O": orange, "W": white], pixelSize: 6) }

        let pieGrid = [
            "....YYYYYYYY....",
            "..YYWWWWWWWWYY..",
            ".WWWWWWWWWWWWWW.",
            "CCCCCCCCCCCCCCCC",
            ".GGGGGGGGGGGGGG.",
            ".GGGGGGGGGGGGGG.",
            "..GGGGGGGGGGGG..",
            "..GGGGGGGGGGGG..",
            "...GGGGGGGGGG...",
            "................",
            "................",
            "................"
        ]
        add("bbc_pieTub", 96, 72, nil) { drawPixelGrid($0, rows: pieGrid, palette: ["Y": yellow, "W": tan, "C": white, "G": gray], pixelSize: 6) }

        let hammerGrid = [
            "...WWWWWWWWWW...",
            "..CCCCCCCCCCCC..",
            "..GGGGGGGGGGGG..",
            "..CCCCCCCCCCCC..",
            "...GGGGGGGGGG...",
            ".......MM.......",
            ".......MM.......",
            ".......MM.......",
            ".......MM.......",
            ".......MM.......",
            ".......MM.......",
            ".......MM.......",
            ".......MM.......",
            ".......YY.......",
            "................",
            "................"
        ]
        add("bbc_hammer", 96, 96, nil) { drawPixelGrid($0, rows: hammerGrid, palette: ["W": white, "C": cyan, "G": gray, "M": orange, "Y": yellow], pixelSize: 6) }

        let rivetGrid = [
            "............",
            "..YYYYYYYY..",
            ".YYWWWWWWYY.",
            ".YYYYYYYYYY.",
            ".OOOOOOOOOO.",
            "....YYYY....",
            "....YYYY....",
            "....YYYY....",
            "....OOOO....",
            "....OOOO....",
            "............",
            "............"
        ]
        add("bbc_rivet", 72, 72, nil) { drawPixelGrid($0, rows: rivetGrid, palette: ["Y": yellow, "W": white, "O": orange], pixelSize: 6) }

        let purseGrid = [
            "....YYYYYY....",
            "...YY....YY...",
            "..YYYYYYYYYY..",
            "..PPPPPPPPPP..",
            ".PPPPPYYPPPPP.",
            ".PPPPPPPPPPPP.",
            ".PPPPDDDDPPPP.",
            ".PPPPPPPPPPPP.",
            ".PPPPPPPPPPPP.",
            ".PPPPDDDDPPPP.",
            "..PPPPPPPPPP..",
            "..............",
            "..............",
            ".............."
        ]
        let parasolGrid = [
            "......YY......",
            "....CCPPCC....",
            "..CCCCPPCCCC..",
            ".CCCCPPPPCCCC.",
            ".PPPPCCCCPPPP.",
            "......YY......",
            "......YY......",
            "......YY......",
            "......YY......",
            "......YY......",
            "....Y.YY......",
            ".....YYY......",
            "..............",
            ".............."
        ]
        let hatGrid = [
            "..............",
            "..............",
            "....RRRRRR....",
            "...RRRRRRRR...",
            "...RRRRRRRR...",
            "...YYYYYYYY...",
            ".RRRRRRRRRRRR.",
            "RRRRRRRRRRRRRR",
            ".DDDDDDDDDDDD.",
            "..............",
            "..............",
            "..............",
            "..............",
            ".............."
        ]
        add("bbc_purse",   84, 84, nil) { drawPixelGrid($0, rows: purseGrid,   palette: ["Y": yellow, "P": pink, "D": magenta], pixelSize: 6) }
        add("bbc_parasol", 84, 84, nil) { drawPixelGrid($0, rows: parasolGrid, palette: ["Y": yellow, "C": cyan, "P": pink], pixelSize: 6) }
        add("bbc_hat",     84, 84, nil) { drawPixelGrid($0, rows: hatGrid,     palette: ["R": red, "Y": yellow, "D": darkRed], pixelSize: 6) }

        // MARK: - Chunky Arcade Pixel Title Marquee ("bbc_logo", 960x200)
        add("bbc_logo", 960, 200, nil) { ctx in
            let ps: CGFloat = 10
            let font: [Character: [String]] = [
                "K": ["10001", "10010", "10100", "11000", "10100", "10010", "10001"],
                "I": ["11111", "00100", "00100", "00100", "00100", "00100", "11111"],
                "L": ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
                "E": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
                "R": ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
                "G": ["01111", "10000", "10000", "10111", "10001", "10001", "01110"],
                "O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
                "A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
                " ": ["000",   "000",   "000",   "000",   "000",   "000",   "000"]
            ]
            let title = Array("KILLER GORILLA")
            let totalCols = title.reduce(0) { $0 + (font[$1]?[0].count ?? 5) + 1 } - 1
            let startX = (960 - CGFloat(totalCols) * ps) / 2
            let baseY: CGFloat = 76
            let rowColors: [CGColor] = [
                white, yellow, yellow, orange, orange, red, darkRed
            ]
            ctx.saveGState()
            ctx.setAllowsAntialiasing(false)
            ctx.setShouldAntialias(false)
            var cx = startX
            for ch in title {
                let g = font[ch] ?? font[" "]!
                let cols = g[0].count
                for ry in 0..<7 {
                    let rowStr = g[ry]
                    let y = baseY + CGFloat(6 - ry) * ps
                    var rx = 0
                    for bit in rowStr {
                        if bit == "1" {
                            // Dark pixel shadow + striped retro color fill
                            ctx.setFillColor(black)
                            ctx.fill(CGRect(x: cx + CGFloat(rx) * ps + 4, y: y - 4, width: ps, height: ps))
                            ctx.setFillColor(rowColors[ry])
                            ctx.fill(CGRect(x: cx + CGFloat(rx) * ps, y: y, width: ps, height: ps))
                        }
                        rx += 1
                    }
                }
                cx += CGFloat(cols + 1) * ps
            }
            // Retro stepped girder bar below marquee
            ctx.setFillColor(red)
            ctx.fill(CGRect(x: 60, y: 24, width: 840, height: 26))
            ctx.setFillColor(black)
            for x in stride(from: 80.0 as CGFloat, to: 880, by: 40) {
                ctx.fill(CGRect(x: x, y: 31, width: 20, height: 12))
            }
            ctx.setFillColor(cyan)
            ctx.fill(CGRect(x: 60, y: 50, width: 840, height: 4))
            ctx.fill(CGRect(x: 60, y: 20, width: 840, height: 4))
            ctx.restoreGState()
        }
    }
}
