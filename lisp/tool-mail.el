;;; tool-mail.el --- 邮件（预留，默认未启用） -*- lexical-binding: t -*-
;;; Commentary:
;; 方案：mbsync（isync）把邮件同步到本地 ~/Mail，mu 建索引，Emacs 里用 mu4e 读写。
;; 发信用 Emacs 自带的 smtpmail。
;;
;; 启用前的准备（Ubuntu / Mint）：
;;   sudo apt install isync maildir-utils mu4e
;;   写 ~/.mbsyncrc（账号、IMAP 服务器）和 ~/.authinfo.gpg（密码，加密保存）
;;   mbsync -a && mu init --maildir ~/Mail --my-address 你的邮箱 && mu index
;; 学校 / Gmail 账号如需 OAuth2，可以配合 oama 或 mutt_oauth2.py 取令牌。
;; 准备好后在 init.el 里取消 (require 'tool-mail) 的注释，并修改下面的地址。
;;
;;   C-c e   打开邮件
;;; Code:

(use-package mu4e
  :ensure nil                          ; 由 apt 的 mu4e 包提供，不从 ELPA 装
  :load-path "/usr/share/emacs/site-lisp/mu4e/"
  :bind ("C-c e" . mu4e)
  :init
  (setq mu4e-maildir "~/Mail"
        mu4e-get-mail-command "mbsync -a"
        mu4e-update-interval (* 10 60)
        mu4e-change-filenames-when-moving t   ; mbsync 需要
        mu4e-view-show-images t
        mu4e-compose-format-flowed t
        mu4e-confirm-quit nil
        message-send-mail-function 'smtpmail-send-it
        message-kill-buffer-on-exit t
        ;; TODO：改成你自己的账号
        user-mail-address "you@example.com"
        smtpmail-smtp-server "smtp.example.com"
        smtpmail-smtp-service 587
        smtpmail-stream-type 'starttls))

(provide 'tool-mail)
;;; tool-mail.el ends here
