extension ROConfig {
    /// The built-in default config, written to `config.json` on first launch.
    public static let defaults: ROConfig = {
        var c = ROConfig()
        c.schema = "./config.schema.json"
        c.fileTypes.text = "open -t %f"
        c.fileTypes.binary = "open %f"
        c.fileTypes.default = "open %f"
        c.fileTypes.custom = [
            CustomType(pattern: "*", magic: "%PDF", name: "PDF Document", action: "open -a Preview %f"),
            CustomType(pattern: "*", magic: "GIF8?a", name: "GIF Picture", action: "open -a Preview %f"),
            CustomType(pattern: "*", magic: "$FFD8FF", name: "JPEG Picture", action: "open -a Preview %f"),
            CustomType(pattern: "*", magic: "$89504E47", name: "PNG Picture", action: "open -a Preview %f"),
            CustomType(pattern: "*.{md,markdown}", name: "Markdown", action: "open -t %f"),
            CustomType(pattern: "*.{mod,xm,s3m,it}", name: "Tracker Module", action: "open %f"),
            CustomType(pattern: "*.{lha,lzh,adf}", name: "Amiga File", action: "open %f"),
        ]
        // Extract commands quote the target (%t) and keep existing files (tar -k, 7z -aos).
        c.archiveTypes = [
            ArchiveType(pattern: "*.zip", name: "ZIP Archive", list: "unzip -l %f", extract: "tar xkf %f -C %t &R"),
            ArchiveType(pattern: "*.{tar.gz,tgz}", name: "tar.gz Archive", list: "tar tzf %f", extract: "tar xzkf %f -C %t &R"),
            ArchiveType(pattern: "*.{tar.bz2,tbz}", name: "tar.bz2 Archive", list: "tar tjf %f", extract: "tar xjkf %f -C %t &R"),
            ArchiveType(pattern: "*.{tar.xz,txz}", name: "tar.xz Archive", list: "tar tJf %f", extract: "tar xJkf %f -C %t &R"),
            ArchiveType(pattern: "*.tar", name: "tar Archive", list: "tar tf %f", extract: "tar xkf %f -C %t &R"),
            ArchiveType(pattern: "*.7z", name: "7-Zip Archive", list: "7z l %f", extract: "7z x -aos %f -o%t &R"),
            ArchiveType(pattern: "*.{lha,lzh}", name: "LhA Archive", list: "lha l %f", extract: "lha x %f &C &R"),
        ]
        c.drives = [
            Drive(label: "/", path: "/"),
            Drive(label: "Home", path: "~"),
            Drive(label: "Desk", path: "~/Desktop"),
            Drive(label: "Down", path: "~/Downloads"),
            Drive(label: "Docs", path: "~/Documents"),
            Drive(label: "Apps", path: "/Applications"),
            Drive(label: "Vol", path: "/Volumes"),
            Drive(label: "iCloud", path: "~/Library/Mobile Documents/com~apple~CloudDocs"),
        ]
        c.hotDirs = ["~", "~/Desktop", "~/Downloads", "~/Documents", "/Applications"]
        c.menu = [
            MenuItem(label: "Terminal Here", function: "terminal"),
            MenuItem(label: "Reveal in Finder", function: "reveal"),
            MenuItem(label: "Disk Usage", command: "du -sh %f &w"),
        ]
        c.hotKeys = [
            HotKey(key: "cmd+shift+t", function: "terminal"),
            // Brings RO to the front from any app.
            HotKey(key: "ctrl+opt+r", function: "front", global: true),
        ]
        typealias B = ButtonConfig
        c.banks = [
            [
                .cmd("Read", "open -t %f"), .cmd("Run", "open %f"), .fn("_Delete", "delete"), .fn("_Move", "move"),
                .fn("_Copy", "copy"), .fn("_Bytes", "bytes"), .fn("All", "all"), .cmd("Arc", "zip -r %R %n &c &r"),

                .fn("_View", "quicklook"), .cmd("_Edit", "open -t %f"), .fn("Touch", "touch"), .fn("Move As", "moveas"),
                .fn("Copy As", "copyas"), .fn("Fit", "fit"), .fn("None", "none"), .fn("ListArc", "listarc"),

                .fn("_Action", "action"), .fn("_Info", "info"), .fn("MakeDir", "makedir"), .fn("_Rename", "rename"),
                .fn("Dup", "dup"), .fn("Refresh", "reload"), .fn("_Pattern", "byname"), .fn("UnArc", "unarc"),
            ],
            [
                .fn("_Terminal", "terminal"), .fn("Reveal", "reveal"), .cmd("Command", "%R &c &w"), .fn("Ta_gs", "tags"),
                .fn("Change", "change"), .fn("Parent", "parent"), .fn("Reverse", "toggle"), .fn("_Disk", "disk"),

                .fn("LSwap", "lswap"), .fn("LFold", "lfold"), .cmd("Shell", "%R &c &w"), .fn("_Protect", "protect"),
                .fn("MD Load", "mdload"), .fn("Root", "root"), .fn("_Update", "update"), .fn("SetDate", "setdate"),

                .fn("LCopy", "lcopy"), .fn("Current", "current"), .fn("Buffers", "buffers"), .fn("Volumes", "volumes"),
                .fn("Directory", "directory"), .fn("Help", "help"), .fn("About", "about"), .fn("Quit", "quit"),
            ],
        ]
        _ = B.self
        return c
    }()
}
