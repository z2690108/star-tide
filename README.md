# Star Tide · 星潮

Godot 4.7.2 / GDScript 竖屏 2D 原型，无外部依赖。
解压后在 Godot 项目管理器导入 project.godot，按 F5。
点击或按空格开始，拖动或用左右方向键驾驶飞船。接金星得分，碰红色障碍结束，点击重玩。

主场景 main.tscn，游戏逻辑与绘制 main.gd。运行逻辑测试用 godot --headless --script smoke.gd。

## 多设备开发
源码包不含 Git 历史。若从压缩包开始，可在 Windows 上使用 GitHub Desktop 从解压后的项目目录创建仓库，选择 Publish repository 并保持私有。连接 Codex 云端到该仓库后，选择同一分支继续工作。本地修改需提交并推送，云端修改合并后在电脑拉取。

## Web
安装对应版本 Godot 导出模板后运行 mkdir -p web，godot --headless --export-release Web web/index.html，再运行 python3 serve.py。浏览器访问 3000 端口。
