;;; core-packages.el --- package.el + use-package -*- lexical-binding: t -*-
;;; Commentary:
;; - 包装在 elpa-<主版本>/ 下，WSL 和 Mint 上 Emacs 版本不同也互不干扰。
;; - 用 use-package 声明每个包；默认全部延迟加载，用到时才 require。
;; - 第一次启动会自动下载所有包（几分钟），之后启动不联网。
;;; Code:

(require 'package)

(setq package-user-dir
      (expand-file-name (format "elpa-%s" emacs-major-version) user-emacs-directory))

(setq package-archives
      (pcase zk/elpa-mirror
        ('tuna '(("gnu"    . "https://mirrors.tuna.tsinghua.edu.cn/elpa/gnu/")
                 ("nongnu" . "https://mirrors.tuna.tsinghua.edu.cn/elpa/nongnu/")
                 ("melpa"  . "https://mirrors.tuna.tsinghua.edu.cn/elpa/melpa/")))
        ('ustc '(("gnu"    . "https://mirrors.ustc.edu.cn/elpa/gnu/")
                 ("nongnu" . "https://mirrors.ustc.edu.cn/elpa/nongnu/")
                 ("melpa"  . "https://mirrors.ustc.edu.cn/elpa/melpa/")))
        (_ '(("gnu"    . "https://elpa.gnu.org/packages/")
             ("nongnu" . "https://elpa.nongnu.org/nongnu/")
             ("melpa"  . "https://melpa.org/packages/")))))

;; 同一个包多个仓库都有时，优先用稳定的 GNU / NonGNU
(setq package-archive-priorities '(("gnu" . 10) ("nongnu" . 5) ("melpa" . 0)))

(setq package-native-compile t
      package-install-upgrade-built-in nil)

(package-initialize)

;; 第一次启动：没有包列表时先下载一次
(unless package-archive-contents
  (message "第一次启动，正在下载包列表…")
  (package-refresh-contents))

;; quickstart 缓存不存在时，启动完成后生成一次
(when (and package-quickstart (not (file-exists-p package-quickstart-file)))
  (add-hook 'emacs-startup-hook #'package-quickstart-refresh))

;;; use-package（Emacs 29 起内置）
(require 'use-package)
(setq use-package-always-ensure t        ; 缺的包自动装
      use-package-always-defer t         ; 默认延迟加载
      use-package-expand-minimally t
      use-package-enable-imenu-support t)

;; 启动分析时显示每个 use-package 的耗时：M-x use-package-report
(when (getenv "EMACS_PROFILE_STARTUP")
  (setq use-package-compute-statistics t))

(defun zk/upgrade-packages ()
  "刷新包列表并升级全部包（Emacs 29 的 package-upgrade-all）。"
  (interactive)
  (package-refresh-contents)
  (package-upgrade-all))

(provide 'core-packages)
;;; core-packages.el ends here
