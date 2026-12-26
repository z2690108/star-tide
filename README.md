# 星潮 · Star Tide

[浏览器试玩](https://z2690108.github.io/star-tide/) · Godot 4.7.2 · GDScript · 竖屏回合制弹球

按住场地拖动瞄准，松手向下发射，滑至红线上方松手取消。重力持续向下，弹球撞击左右墙和砖块后反弹，落到底部弧线回收。飞行时点击切换三倍速。左上角暂停键或右上角问号可暂停并查看规则。

- 每点伤害计 10 分。方块归零时消失。全部球回收后方块升一格，触及红线则结束。
- 青色 +1 从下一轮起永久增加一颗球，持续到本局结束。
- 金色 ×2 令接下来三轮的直接撞击造成两点伤害，再次获得刷新持续时间。
- 紫色星爆对周围八格各造成一点伤害，可连锁触发其他强化。

## 开发与测试

在 Godot 导入 project.godot 后按 F5。命令行首次运行先导入字体，再运行测试。Web 构建需要对应版本的单线程导出模板。

```sh
godot --headless --editor --import
godot --headless --script smoke.gd
mkdir -p web
godot --headless --export-release Web web/index.html
python3 serve.py
```

打开 http://localhost:3000/ 。Orbit.otf 为 Noto Sans CJK SC Bold 字体子集，授权见 FONT-LICENSE.txt。新增文字需更新字体子集。

版本记录见 [CHANGELOG.md](CHANGELOG.md)，跨对话交接见 [PROJECT.md](PROJECT.md)。
