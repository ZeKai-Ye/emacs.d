;;; zk-platform.el --- 平台判断与机器本地设置 -*- lexical-binding: t -*-
;;; Commentary:
;; 所有"这台机器和那台机器不一样"的判断都集中在这里。
;; 其他模块只用下面这几个函数/变量，不自己去判断系统。
;;; Code:

(require 'seq)
(require 'subr-x)
(require 'url-util)

(defconst zk/wsl-p
  (and (eq system-type 'gnu/linux)
       (or (getenv "WSL_DISTRO_NAME")
           (and (file-readable-p "/proc/version")
                (with-temp-buffer
                  (insert-file-contents "/proc/version")
                  (let ((case-fold-search t))
                    (search-forward "microsoft" nil t))))))
  "非 nil 表示运行在 WSL 里。")

(defconst zk/linux-p (eq system-type 'gnu/linux)
  "Linux（包括 WSL）。")

(defconst zk/windows-p (eq system-type 'windows-nt)
  "原生 Windows（不推荐长期使用，保留兼容）。")

(defconst zk/gui-p (or (display-graphic-p) (daemonp))
  "图形界面（或守护进程，之后会开图形 frame）。")

;;; 机器本地设置，由 local.el 覆盖（参考 local.example.el）

(defgroup zk nil "个人配置。" :group 'convenience :prefix "zk/")

(defvar zk/elpa-mirror nil
  "包仓库镜像：nil 用官方源；`tuna' 清华镜像；`ustc' 中科大镜像。
在国内网络下官方源很慢时设置。")

(defvar zk/font-latin nil
  "英文字体名；nil 时从 `zk/font-latin-candidates' 里自动选第一个已安装的。")

(defvar zk/font-latin-candidates
  '("JetBrains Mono" "Cascadia Code" "Iosevka" "Fira Code" "DejaVu Sans Mono")
  "英文等宽字体候选。")

(defvar zk/font-cjk nil
  "中文字体名；nil 时从 `zk/font-cjk-candidates' 里自动选。")

(defvar zk/font-cjk-candidates
  '("Sarasa Mono SC" "LXGW WenKai Mono" "Noto Sans Mono CJK SC"
    "Noto Sans CJK SC" "Source Han Sans SC" "WenQuanYi Micro Hei Mono"
    "Microsoft YaHei" "DengXian")
  "中文字体候选。Sarasa Mono（更纱黑体）中英文宽度正好 2:1，表格能对齐。")

(defvar zk/font-size 110
  "字号，单位 1/10 pt。高分屏可以调到 120–140。")

(defvar zk/notes-directory (expand-file-name "~/notes/")
  "笔记（denote）目录。建议放进一个 git 仓库，两台机器同步。")

(defvar zk/org-directory nil
  "Org 日程、收集箱、学习计时目录；默认是笔记目录下的 org/，跟笔记一起同步。")

(defvar zk/blog-directory
  (and (file-directory-p "/mnt/e/tasty-transit/src/content/blog/")
       "/mnt/e/tasty-transit/src/content/blog/")
  "博客（tasty-transit）文章目录；C-c n P 发布到这里。")

(defvar zk/blog-author "shizuku"
  "博客文章默认作者（src/content/authors/ 里的文件名）。")

(defvar zk/code-directories (list (expand-file-name "~/code/"))
  "代码项目所在目录，project.el 会在这些目录下找项目。")

(defvar zk/local-packages nil
  "本地开发中的包：((FEATURE . 目录) ...)，目录不存在时自动跳过。
例如 \\='((nga-reader . \"~/projects/nga-reader/lisp\"))。")

;; 读取 local.el（只设变量，最早加载）
(let ((local (expand-file-name "local.el" user-emacs-directory)))
  (when (file-exists-p local)
    (load local nil t)))

(unless zk/org-directory
  (setq zk/org-directory (expand-file-name "org/" zk/notes-directory)))

;; 本地开发中的包：只加入 load-path，具体命令由各模块按需 autoload
(dolist (pkg zk/local-packages)
  (let ((dir (expand-file-name (cdr pkg))))
    (when (file-directory-p dir)
      (add-to-list 'load-path dir))))

;;; 小工具

(defun zk/first-installed-font (candidates)
  "CANDIDATES 中第一个本机已安装的字体。"
  (and (display-graphic-p)
       (seq-find (lambda (f) (find-font (font-spec :family f))) candidates)))

(defun zk/wsl-windows-path (path)
  "把 WSL 里的 PATH 转成 Windows 能打开的路径（\\\\wsl.localhost\\...）。"
  (string-trim (shell-command-to-string
                (format "wslpath -w %s" (shell-quote-argument (expand-file-name path))))))

(defun zk/open-externally (target)
  "用系统默认程序打开 TARGET（网址、file:// 链接或文件）。WSL 下交给 Windows。"
  (interactive "sURL 或文件: ")
  (when (string-prefix-p "file://" target)
    (setq target (url-unhex-string (string-remove-prefix "file://" target))))
  (cond
   (zk/wsl-p
    ;; 本地文件先转成 Windows 路径，Windows 的浏览器/程序才能打开
    (when (file-exists-p target)
      (setq target (zk/wsl-windows-path target)))
    (if (executable-find "wslview")
        (start-process "wslview" nil "wslview" target)
      (start-process "cmd" nil "/mnt/c/Windows/System32/cmd.exe" "/c" "start" "" target)))
   (zk/windows-p (w32-shell-execute "open" target))
   (t (start-process "xdg-open" nil "xdg-open" target))))

(defun zk/call-when-shown (fn)
  "当前缓冲区真正显示到窗口里时才调用 FN（已显示则立即调用）。"
  (if (get-buffer-window (current-buffer) t)
      (funcall fn)
    (let ((buf (current-buffer)) hook)
      (setq hook (lambda (_win)
                   (when (buffer-live-p buf)
                     (with-current-buffer buf
                       (remove-hook 'window-buffer-change-functions hook t)
                       (funcall fn)))))
      (add-hook 'window-buffer-change-functions hook nil t))))

(provide 'zk-platform)
;;; zk-platform.el ends here
