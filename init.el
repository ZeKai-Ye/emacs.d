;;; init.el --- 入口：按顺序加载各模块 -*- lexical-binding: t -*-
;;; Commentary:
;; 一套配置，WSL（Windows 上的主力环境）和 Linux Mint 共用。
;; 机器之间的差异只放在两处：
;;   lisp/zk-platform.el  自动判断 WSL / Linux / 原生 Windows
;;   local.el             每台机器自己的路径、字体等（不进 git，参考 local.example.el）
;;
;; 模块命名：core-* 基础设施，lang-* 语言/文档格式，tool-* 工具。
;; 想暂时关掉某个模块，把对应的 require 注释掉即可。
;;; Code:

(when (version< emacs-version "29.1")
  (error "这套配置需要 Emacs 29.1 或更新版本，当前是 %s" emacs-version))

(add-to-list 'load-path (expand-file-name "lisp" user-emacs-directory))
(add-to-list 'load-path (expand-file-name "site-lisp" user-emacs-directory))

;; 启动分析模式下记录每个模块的实际耗时（见 early-init.el）
(when (getenv "EMACS_PROFILE_STARTUP")
  (defvar zk/require-times nil)
  (define-advice require (:around (orig feature &rest args) zk-time)
    (if (featurep feature)
        (apply orig feature args)
      (let ((start (current-time)))
        (prog1 (apply orig feature args)
          (push (cons feature (* 1000.0 (float-time (time-since start))))
                zk/require-times))))))

;; custom.el 只用来存放 M-x customize 自动写入的内容，不手写配置
(setq custom-file (expand-file-name "custom.el" user-emacs-directory))

;;; 基础
(require 'zk-platform)        ; 平台判断 + 读取 local.el
(require 'core-packages)      ; package.el + use-package，镜像
(require 'core-defaults)      ; 编码、备份、历史、通用行为
(require 'core-ui)            ; 主题、字体、状态栏、图标、文件树
(require 'core-completion)    ; vertico / consult / corfu / embark
(require 'core-editing)       ; 编辑辅助
(require 'core-project)       ; project.el、magit、终端
(require 'core-input)         ; 中文输入：emacs-rime

;;; 写作与学习
(require 'lang-org)           ; Org、笔记（denote）、日程
(require 'tool-notes)         ; 笔记模板、周复盘、学习计时、同步、发布博客
(require 'lang-markdown)      ; Markdown 写作与预览
(require 'tool-reading)       ; PDF / epub / devdocs / 网页
(require 'tool-greek)         ; 古希腊语阅读（fgb）

;;; 编程与系统
(require 'lang-c)             ; C/C++：clangd、编译运行、调试
(require 'tool-xv6)           ; xv6 实验：一键启动、内核调试、评分
(require 'tool-systems)       ; 系统学习：man、汇编查看、远程主机

;;; 菜单面板（放在最后，引用上面各模块的命令）
(require 'core-menu)          ; C-c m / F9 总菜单；C-c n / r / x / s 子菜单

;;; 以后再开（目前是占位，开之前先看文件里的说明）
;; (require 'tool-papers)     ; 论文：Zotero + citar + org-noter
;; (require 'tool-mail)       ; 邮件：mu4e + mbsync

(when (file-exists-p custom-file)
  (load custom-file nil t))

(provide 'init)
;;; init.el ends here
