; Simplified Chinese overrides layered on top of Inno Setup compiler:Default.isl
; Note: Saved as UTF-8 so Inno Setup 6 parses all Chinese wizard prompts cleanly.
[LangOptions]
LanguageName=简体中文
LanguageID=$0804
LanguageCodePage=936

[Messages]
SetupAppTitle=安装程序
SetupWindowTitle=安装 - %1
ButtonBack=< 上一步(&B)
ButtonNext=下一步(&N) >
ButtonInstall=安装(&I)
ButtonOK=确定
ButtonCancel=取消
ButtonYes=是(&Y)
ButtonYesToAll=全是(&A)
ButtonNo=否(&N)
ButtonNoToAll=全否(&O)
ButtonFinish=完成(&F)
ButtonBrowse=浏览(&R)...
WizardWelcome=欢迎使用 %1 安装向导
WelcomeLabel1=欢迎使用 [name] 安装向导
WelcomeLabel2=即将安装 [name/ver] 到您的电脑。%n%n建议先关闭正在运行的 MediaNook 后再继续。
WizardLicense=开源许可协议
LicenseLabel=在继续之前，请阅读以下 MIT 开源许可协议。
LicenseAccepted=我同意此协议(&A)
LicenseNotAccepted=我不同意此协议(&D)
WizardSelectDir=选择目标位置
SelectDirLabel3=安装程序将把 [name] 安装到以下文件夹。
WizardSelectTasks=选择附加任务
SelectTasksLabel2=选择安装 [name] 时希望执行的附加任务，然后点击「下一步」。
WizardReady=准备安装
ReadyLabel1=安装程序已准备好将 [name] 安装到您的电脑。
WizardInstalling=正在安装
InstallingLabel=请稍候，安装程序正在将 [name] 安装到您的电脑。
FinishedHeadingLabel=正在完成 [name] 安装向导
FinishedLabelNoIcons=安装程序已完成 [name] 的安装。
FinishedLabel=安装程序已完成 [name] 的安装。您可以通过桌面或开始菜单快捷方式启动本软件。
ClickFinish=点击「完成」退出安装向导。

[CustomMessages]
CreateDesktopIcon=创建桌面快捷方式(&D)
AdditionalIcons=快捷方式：
LaunchProgram=启动 %1
AssocGroup=Windows 资源管理器集成：
AssocBooks=为电子书注册「打开方式」(.epub, .mobi, .azw3, .pdf, .txt)
AssocComics=为漫画压缩包注册「打开方式」(.cbz, .cbr, .cb7)
AssocMedia=为视频与音频注册「打开方式」(.mp4, .mkv, .flac, .mp3)
