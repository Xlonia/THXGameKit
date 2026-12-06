@echo off
rem THXGameKit 编辑器独立进程启动（与标题画面进程完全独立）
rem 【m128】kit 仓树内 project.godot 恒为改名态 standalone——防止 th75 编辑器
rem 把嵌套 checkout 当项目扫描（全局类缓存被刷根因——作者编辑器打开 th75 即坏）。
rem 【m171c 首页缺失终修】本副本（独立 checkout）的 project.godot 改为**永久在位**
rem （.gitignore 已忽略=不进库、不影响 th75 内嵌套侧）——Godot 首页项目清单
rem 恒可识别；本 bat 只做"缺则恢复"兜底，关闭后**不再删除**。
rem 铁则：任何流程（bat/AI 验证/git 操作）都不得删除本副本的 project.godot。
cd /d "%~dp0"
if not exist project.godot copy /y project.godot.standalone project.godot >nul
start /wait "" "Godot_v4.7.2-stable_win64.exe" --path . "res://scenes/danmaku_editor.tscn"
