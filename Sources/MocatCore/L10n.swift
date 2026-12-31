import Foundation

public enum AppLanguage: String, Sendable {
    case en
    case zhHans

    public static func current(preferredLanguages: [String] = Locale.preferredLanguages) -> AppLanguage {
        guard let first = preferredLanguages.first?.lowercased() else { return .en }
        return first.hasPrefix("zh") ? .zhHans : .en
    }
}

public enum L10n {
    private static func pick(en: String, zh: String, language: AppLanguage = .current()) -> String {
        switch language {
        case .en: return en
        case .zhHans: return zh
        }
    }

    public enum Common {
        public static func ok(language: AppLanguage = .current()) -> String {
            pick(en: "OK", zh: "好", language: language)
        }

        public static func cancel(language: AppLanguage = .current()) -> String {
            pick(en: "Cancel", zh: "取消", language: language)
        }

        public static func openSystemSettings(language: AppLanguage = .current()) -> String {
            pick(en: "Open System Settings", zh: "打开系统设置", language: language)
        }
    }

    public enum Menu {
        public static func running(_ version: String?, language: AppLanguage = .current()) -> String {
            if let version, !version.isEmpty {
                return pick(en: "mihomo Running (\(version))", zh: "mihomo 运行中 (\(version))", language: language)
            }
            return pick(en: "mihomo Running", zh: "mihomo 运行中", language: language)
        }

        public static func stopped(language: AppLanguage = .current()) -> String {
            pick(en: "mihomo Stopped", zh: "mihomo 未运行", language: language)
        }

        public static func systemProxy(language: AppLanguage = .current()) -> String {
            pick(en: "System Proxy", zh: "系统代理", language: language)
        }

        public static func tunMode(language: AppLanguage = .current()) -> String {
            pick(en: "TUN Mode", zh: "TUN 模式", language: language)
        }

        public static func outboundMode(language: AppLanguage = .current()) -> String {
            pick(en: "Outbound Mode", zh: "出站模式", language: language)
        }

        public static func mode(_ mode: ProxyMode, language: AppLanguage = .current()) -> String {
            switch mode {
            case .rule:
                return pick(en: "Rule", zh: "规则模式", language: language)
            case .global:
                return pick(en: "Global", zh: "全局代理", language: language)
            case .direct:
                return pick(en: "Direct", zh: "直接连接", language: language)
            }
        }

        public static func subscriptions(language: AppLanguage = .current()) -> String {
            pick(en: "Subscriptions", zh: "订阅配置", language: language)
        }

        public static func noSubscriptions(language: AppLanguage = .current()) -> String {
            pick(en: "No Subscriptions — Add in Settings…", zh: "暂无订阅，请在设置中添加…", language: language)
        }

        public static func openWebUI(language: AppLanguage = .current()) -> String {
            pick(en: "Open Web UI", zh: "打开 Web 面板", language: language)
        }

        public static func updateCurrentSubscription(language: AppLanguage = .current()) -> String {
            pick(en: "Update Current Subscription", zh: "更新当前订阅", language: language)
        }

        public static func editConfig(language: AppLanguage = .current()) -> String {
            pick(en: "Edit Current Configuration…", zh: "编辑当前配置…", language: language)
        }

        public static func settings(language: AppLanguage = .current()) -> String {
            pick(en: "Settings…", zh: "设置…", language: language)
        }

        public static func startCore(language: AppLanguage = .current()) -> String {
            pick(en: "Start Core", zh: "启动内核", language: language)
        }

        public static func restartCore(language: AppLanguage = .current()) -> String {
            pick(en: "Restart Core", zh: "重启内核", language: language)
        }

        public static func stopCore(language: AppLanguage = .current()) -> String {
            pick(en: "Stop Core", zh: "停止内核", language: language)
        }

        public static func quit(language: AppLanguage = .current()) -> String {
            pick(en: "Quit Mocat", zh: "退出 Mocat", language: language)
        }
    }

    public enum Settings {
        public static func title(language: AppLanguage = .current()) -> String {
            pick(en: "Mocat Settings", zh: "Mocat 设置", language: language)
        }

        public static func generalTab(language: AppLanguage = .current()) -> String {
            pick(en: "General", zh: "通用", language: language)
        }

        public static func subscriptionsTab(language: AppLanguage = .current()) -> String {
            pick(en: "Subscriptions", zh: "订阅", language: language)
        }

        public static func aboutTab(language: AppLanguage = .current()) -> String {
            pick(en: "About", zh: "关于", language: language)
        }

        public static func launchAtLogin(language: AppLanguage = .current()) -> String {
            pick(en: "Open Mocat at login", zh: "登录时打开 Mocat", language: language)
        }

        public static func loginApprovalHint(language: AppLanguage = .current()) -> String {
            pick(
                en: "Allow Mocat in System Settings → Login Items to launch automatically.",
                zh: "请在「系统设置 → 登录项」中允许 Mocat 开机启动。",
                language: language
            )
        }

        public static func shortcutsSection(language: AppLanguage = .current()) -> String {
            pick(en: "Global Shortcuts", zh: "全局快捷键", language: language)
        }

        public static func systemProxyShortcut(language: AppLanguage = .current()) -> String {
            pick(en: "Toggle System Proxy", zh: "切换系统代理", language: language)
        }

        public static func tunShortcut(language: AppLanguage = .current()) -> String {
            pick(en: "Toggle TUN Mode", zh: "切换 TUN 模式", language: language)
        }

        public static func noShortcut(language: AppLanguage = .current()) -> String {
            pick(en: "None", zh: "未设置", language: language)
        }

        public static func recordingShortcut(language: AppLanguage = .current()) -> String {
            pick(en: "Press shortcut…", zh: "请按下快捷键…", language: language)
        }

        public static func clearShortcut(language: AppLanguage = .current()) -> String {
            pick(en: "Clear Shortcut", zh: "清除快捷键", language: language)
        }

        public static func shortcutNeedsModifier(language: AppLanguage = .current()) -> String {
            pick(
                en: "Include at least one modifier key (⌘, ⌥, or ⌃).",
                zh: "请至少包含一个修饰键（⌘、⌥ 或 ⌃）。",
                language: language
            )
        }

        public static func shortcutAlreadyInUse(language: AppLanguage = .current()) -> String {
            pick(
                en: "This shortcut is already in use by macOS or another app.",
                zh: "该快捷键已被系统或其他应用占用。",
                language: language
            )
        }

        public static func shortcutConflictOther(language: AppLanguage = .current()) -> String {
            pick(
                en: "This shortcut is already assigned to the other Mocat action.",
                zh: "该快捷键已分配给 Mocat 的另一项操作。",
                language: language
            )
        }

        public static func shortcutRegistrationFailed(status: Int32, language: AppLanguage = .current()) -> String {
            pick(
                en: "Failed to register shortcut (error \(status)).",
                zh: "注册快捷键失败（错误码 \(status)）。",
                language: language
            )
        }

        public static func coreSection(language: AppLanguage = .current()) -> String {
            pick(en: "Core & Permissions", zh: "内核与权限", language: language)
        }

        public static func coreFooter(language: AppLanguage = .current()) -> String {
            pick(
                en: "mihomo starts and stops strictly with Mocat. Authorizing TUN grants a local binary permission without installing a persistent background daemon.",
                zh: "mihomo 始终随 Mocat 启动和退出；授权 TUN 仅赋予本地内核权限，不会安装常驻后台服务。",
                language: language
            )
        }

        public static func mihomoCoreLabel(language: AppLanguage = .current()) -> String {
            pick(en: "mihomo Core", zh: "mihomo 内核", language: language)
        }

        public static func notInstalled(language: AppLanguage = .current()) -> String {
            pick(en: "Not Installed", zh: "未安装", language: language)
        }

        public static func autoInstall(language: AppLanguage = .current()) -> String {
            pick(en: "Install", zh: "自动安装", language: language)
        }

        public static func checkForUpdates(language: AppLanguage = .current()) -> String {
            pick(en: "Check Updates", zh: "检查更新", language: language)
        }

        public static func updateTo(_ version: String, language: AppLanguage = .current()) -> String {
            pick(en: "Update to \(version)", zh: "更新到 \(version)", language: language)
        }

        public static func uninstall(language: AppLanguage = .current()) -> String {
            pick(en: "Uninstall", zh: "卸载", language: language)
        }

        public static func uninstalling(language: AppLanguage = .current()) -> String {
            pick(en: "Uninstalling…", zh: "正在卸载…", language: language)
        }

        public static func uninstallConfirmTitle(language: AppLanguage = .current()) -> String {
            pick(en: "Uninstall mihomo Core?", zh: "卸载 mihomo 内核？", language: language)
        }

        public static func uninstallConfirmMessage(_ source: MihomoSource, language: AppLanguage = .current()) -> String {
            switch source {
            case .homebrew:
                return pick(
                    en: "Mocat will stop the running core and run \"brew uninstall mihomo\".",
                    zh: "Mocat 将停止正在运行的内核并执行 \"brew uninstall mihomo\"。",
                    language: language
                )
            case .managed:
                return pick(
                    en: "Mocat will stop the running core and remove the managed mihomo binary.",
                    zh: "Mocat 将停止正在运行的内核并删除 Mocat 下载的 mihomo 内核。",
                    language: language
                )
            case .path:
                return pick(
                    en: "This mihomo binary was installed outside Homebrew and Mocat; please remove it manually.",
                    zh: "该 mihomo 位于外部 PATH，请手动删除。",
                    language: language
                )
            }
        }

        public static func upToDate(language: AppLanguage = .current()) -> String {
            pick(en: "Up to date", zh: "已是最新", language: language)
        }

        public static func checking(language: AppLanguage = .current()) -> String {
            pick(en: "Checking…", zh: "检查中…", language: language)
        }

        public static func installingViaHomebrew(language: AppLanguage = .current()) -> String {
            pick(en: "Installing via Homebrew…", zh: "正在通过 Homebrew 安装…", language: language)
        }

        public static func upgradingViaHomebrew(language: AppLanguage = .current()) -> String {
            pick(en: "Upgrading via Homebrew…", zh: "正在通过 Homebrew 更新…", language: language)
        }

        public static func downloadingFromGitHub(language: AppLanguage = .current()) -> String {
            pick(en: "Downloading from GitHub…", zh: "正在从 GitHub 下载…", language: language)
        }

        public static func verifyingBinary(language: AppLanguage = .current()) -> String {
            pick(en: "Verifying binary…", zh: "正在校验内核…", language: language)
        }

        public static func sourceLabel(_ source: MihomoSource, language: AppLanguage = .current()) -> String {
            switch source {
            case .homebrew:
                return "Homebrew"
            case .path:
                return "PATH"
            case .managed:
                return pick(en: "Managed", zh: "托管版", language: language)
            }
        }

        public static func tunPermissionLabel(language: AppLanguage = .current()) -> String {
            pick(en: "TUN Permission", zh: "TUN 权限", language: language)
        }

        public static func authorized(language: AppLanguage = .current()) -> String {
            pick(en: "Authorized", zh: "已授权", language: language)
        }

        public static func notAuthorized(language: AppLanguage = .current()) -> String {
            pick(en: "Not Authorized", zh: "未授权", language: language)
        }

        public static func authorize(language: AppLanguage = .current()) -> String {
            pick(en: "Authorize…", zh: "授权…", language: language)
        }

        public static func revoke(language: AppLanguage = .current()) -> String {
            pick(en: "Revoke", zh: "撤销", language: language)
        }

        public static func subscriptionsHeader(language: AppLanguage = .current()) -> String {
            pick(en: "Subscriptions", zh: "订阅配置", language: language)
        }

        public static func subscriptionsCountHint(_ count: Int, language: AppLanguage = .current()) -> String {
            pick(
                en: "\(count) \(count == 1 ? "profile" : "profiles") · Double-click to switch",
                zh: "\(count) 个 · 双击切换",
                language: language
            )
        }

        public static func emptySubscriptionsHint(language: AppLanguage = .current()) -> String {
            pick(en: "Click + below to add a subscription URL", zh: "点击下方 + 添加订阅地址", language: language)
        }

        public static func activeBadge(language: AppLanguage = .current()) -> String {
            pick(en: "Active", zh: "使用中", language: language)
        }

        public static func justNow(language: AppLanguage = .current()) -> String {
            pick(en: "Just now", zh: "刚刚更新", language: language)
        }

        public static func updatingBadge(language: AppLanguage = .current()) -> String {
            pick(en: "Updating…", zh: "更新中…", language: language)
        }

        public static func failedBadge(language: AppLanguage = .current()) -> String {
            pick(en: "Failed", zh: "失败", language: language)
        }

        public static func addSubscription(language: AppLanguage = .current()) -> String {
            pick(en: "Add Subscription", zh: "添加订阅", language: language)
        }

        public static func removeSubscription(language: AppLanguage = .current()) -> String {
            pick(en: "Remove Subscription", zh: "删除订阅", language: language)
        }

        public static func updateSelected(language: AppLanguage = .current()) -> String {
            pick(en: "Update", zh: "更新选中", language: language)
        }

        public static func updateAll(language: AppLanguage = .current()) -> String {
            pick(en: "Update All", zh: "全部更新", language: language)
        }

        public static func editCurrentConfig(language: AppLanguage = .current()) -> String {
            pick(en: "Edit Active Config", zh: "编辑当前配置", language: language)
        }

        public static func revealProfilesFolder(language: AppLanguage = .current()) -> String {
            pick(en: "Show Config Folder", zh: "在 Finder 中显示配置目录", language: language)
        }

        public static func subscriptionNameLabel(language: AppLanguage = .current()) -> String {
            pick(en: "Name (optional)", zh: "名称（留空自动命名）", language: language)
        }

        public static func subscriptionURLLabel(language: AppLanguage = .current()) -> String {
            pick(en: "Subscription URL", zh: "订阅地址", language: language)
        }

        public static func addAndFetch(language: AppLanguage = .current()) -> String {
            pick(en: "Add & Fetch", zh: "添加并拉取", language: language)
        }

        public static func authorLabel(language: AppLanguage = .current()) -> String {
            pick(en: "Author", zh: "作者", language: language)
        }

        public static func repositoryLabel(language: AppLanguage = .current()) -> String {
            pick(en: "Repository", zh: "项目仓库", language: language)
        }

        public static func versionTooltip(version: String, build: String?, language: AppLanguage = .current()) -> String {
            if let build, !build.isEmpty {
                return pick(en: "Version \(version) (\(build))", zh: "版本 \(version) (\(build))", language: language)
            }
            return pick(en: "Version \(version)", zh: "版本 \(version)", language: language)
        }
    }

    public enum Alert {
        public static func errorTitle(language: AppLanguage = .current()) -> String {
            pick(en: "Mocat", zh: "Mocat 提示", language: language)
        }

        public static func tunRequiresAuthTitle(language: AppLanguage = .current()) -> String {
            pick(en: "TUN Permission Required", zh: "开启 TUN 需要先授权", language: language)
        }

        public static func tunRequiresAuthMessage(language: AppLanguage = .current()) -> String {
            pick(
                en: "TUN mode requires root permission on the local mihomo binary to create a virtual interface. Authorize once with your macOS password; mihomo still starts and stops strictly with Mocat.",
                zh: "TUN 模式需要为本地 mihomo 内核赋予管理员权限以创建虚拟网卡。输入一次系统密码即可授权，内核依然严格随 Mocat 启动和退出。",
                language: language
            )
        }

        public static func authorizeNow(language: AppLanguage = .current()) -> String {
            pick(en: "Authorize", zh: "立即授权", language: language)
        }

        public static func cancel(language: AppLanguage = .current()) -> String {
            pick(en: "Cancel", zh: "取消", language: language)
        }

        public static func ok(language: AppLanguage = .current()) -> String {
            pick(en: "OK", zh: "好", language: language)
        }
    }

    public enum Error {
        public static func binaryNotFound(language: AppLanguage = .current()) -> String {
            pick(en: "mihomo is not installed. Click Install in Settings → General.", zh: "未安装 mihomo 内核，请在「设置 → 通用」中点击自动安装。", language: language)
        }

        public static func noActiveSubscription(language: AppLanguage = .current()) -> String {
            pick(en: "No active subscription. Add a subscription URL in Settings → Subscriptions.", zh: "尚未配置订阅，请在「设置 → 订阅」中添加订阅地址。", language: language)
        }

        public static func invalidSubscriptionURL(_ url: String, language: AppLanguage = .current()) -> String {
            pick(en: "Invalid subscription URL: \(url)", zh: "无效的订阅地址：\(url)", language: language)
        }

        public static func subscriptionFetchFailed(_ detail: String, language: AppLanguage = .current()) -> String {
            pick(en: "Failed to fetch subscription: \(detail)", zh: "拉取订阅失败：\(detail)", language: language)
        }

        public static func configNotFound(_ path: String, language: AppLanguage = .current()) -> String {
            pick(en: "Cached configuration file not found at \(path). Try updating the subscription.", zh: "未找到本地缓存配置（\(path)），请先更新订阅。", language: language)
        }

        public static func missingControllerConfig(language: AppLanguage = .current()) -> String {
            pick(en: "external-controller is not configured in the active subscription.", zh: "当前订阅配置中未设置 external-controller。", language: language)
        }

        public static func missingProxyPort(language: AppLanguage = .current()) -> String {
            pick(en: "No mixed-port, port, or socks-port found in the active subscription.", zh: "当前订阅配置中未找到代理端口（mixed-port / port / socks-port）。", language: language)
        }

        public static func validationFailed(_ output: String, language: AppLanguage = .current()) -> String {
            pick(en: "Configuration validation failed: \(output)", zh: "配置校验失败（已保留旧配置）：\(output)", language: language)
        }

        public static func apiError(_ message: String, language: AppLanguage = .current()) -> String {
            pick(en: "mihomo API error: \(message)", zh: "mihomo 接口错误：\(message)", language: language)
        }

        public static func tunNotAuthorized(language: AppLanguage = .current()) -> String {
            pick(en: "TUN permission has not been authorized yet.", zh: "尚未授权 TUN 权限。", language: language)
        }

        public static func installFailed(_ message: String, language: AppLanguage = .current()) -> String {
            pick(en: "Failed to install mihomo: \(message)", zh: "安装 mihomo 失败：\(message)", language: language)
        }

        public static func cancelled(language: AppLanguage = .current()) -> String {
            pick(en: "Operation was cancelled.", zh: "操作已取消。", language: language)
        }
    }
}
