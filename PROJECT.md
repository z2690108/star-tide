# 星潮 Star Tide ｜ 项目交接

## 目标与工作方式
近期开发者只有 iPhone。通过聊天提出修改，在云端用 Godot 构建，以 Safari 竖屏触控试玩。以后在 Windows 上继续开发。目标是让访客无需登录即可通过 GitHub Pages 玩游戏。游戏名和飞船玩法均为暂定原型，尚未确定最终类型。

## 已有内容
- Godot 4.7.2，GDScript，Compatibility 渲染器，480 × 840。主场景 main.tscn，逻辑和绘制在 main.gd。
- 点按开始，拖动飞船接金星、躲红色障碍，碰撞后可重开。电脑可用方向键和空格。
- 单线程 Web 导出配置在 export_presets.cfg。serve.py 在 3000 端口提供开发预览。云端个人预览需要账号，不能作为公开网址。
- 无界面启动、计分、碰撞、重开测试已通过。Chromium 390 × 844 触屏模拟已验证点按进入游戏。尚未确认 iPhone Safari 真机表现。

## 继续开发
在工程目录执行以下命令，需要安装匹配版本的 Godot Web 导出模板。
```sh
godot --headless --script smoke.gd
mkdir -p web
godot --headless --export-release Web web/index.html
python3 serve.py
```
已有服务时无需重复启动。若引擎版本或 WASM 内容变化，需要重启服务刷新压缩缓存。

## 归档时的发布进度
云端 Git 主分支为 main。GitHub 已连接，但新建仓库返回 403。尚未推送或启用 Pages。
建议将工程和本文件放入私有仓库 star-tide-source。仅向公开仓库 star-tide 发布 web/ 下的 index* 文件和 .nojekyll，不上传工程、聊天记录或凭据。浏览器端资源可被下载，不能包含秘密。
启用 Pages 后，选择 main 分支根目录，检查匿名访问、WASM 加载和 Safari 触屏。只有验证成功后才将网址标记为已发布。
