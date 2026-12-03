;;; local.el --- 这台机器自己的设置（复制本文件为 local.el 再修改） -*- lexical-binding: t -*-
;;; Commentary:
;; local.el 不进 git，每台机器各一份。这里只设变量，最先加载。
;; 用不到的行保持注释即可，都有默认值。
;;; Code:

;; 国内网络下官方包源很慢时，换成镜像：'tuna（清华）或 'ustc（中科大）
;; (setq zk/elpa-mirror 'tuna)

;; 字体（不设则自动从候选列表里选第一个已安装的）
;; (setq zk/font-latin "JetBrains Mono")
;; (setq zk/font-cjk "Sarasa Mono SC")
;; (setq zk/font-size 120)   ; 高分屏可调大

;; 目录
;; (setq zk/notes-directory "~/notes/")
;; (setq zk/org-directory "~/notes/org/")   ; 默认就是这个
;; (setq zk/blog-directory "/mnt/e/tasty-transit/src/content/blog/")  ; 博客文章目录
;; (setq zk/blog-author "shizuku")
;; (setq zk/code-directories '("~/code/" "~/os-lab/"))

;; 本地开发中的包（目录不存在时自动跳过）
;; (setq zk/local-packages
;;       '((nga-reader . "~/projects/nga-reader/lisp")))

;; 论文（启用 tool-papers 后）
;; (setq zk/bib-file "/mnt/c/Users/yzk_1/Zotero/library.bib")
;; (setq zk/papers-directory "/mnt/c/Users/yzk_1/Zotero/storage/")

;;; local.el ends here
