# 星潮 · v1.8.1-rc2 验收

[公开试玩](https://z2690108.github.io/star-tide/) · [连续发射录像](volley.mp4) · [性能对照](https://github.com/z2690108/star-tide/blob/main/ART.md)

使用 Godot 4.7.2 的实际渲染帧。固定盘面采用种子 140018，初始相位 1.75。录像左右分别是正常速度与三倍速，中心砖从 12 耐久逐次降至 0，采样 30 FPS。静态截图点击可放大。手机尺寸为模拟视口。

## 顶栏、道具与帮助

| rc1 | rc2 |
|---|---|
|[![hud360-0](old-hud360-0.png)](old-hud360-0.png)|[![hud360-0](hud360-0.png)](hud360-0.png)|
|[![hud390-2](old-hud390-2.png)](old-hud390-2.png)|[![hud390-2](hud390-2.png)](hud390-2.png)|
|[![hud480-4](old-hud480-4.png)](old-hud480-4.png)|[![hud480-4](hud480-4.png)](hud480-4.png)|
|[![help360-1](old-help360-1.png)](old-help360-1.png)|[![help360-1](help360-1.png)](help360-1.png)|
|[![info390-3](old-info390-3.png)](old-info390-3.png)|[![info390-3](info390-3.png)](info390-3.png)|
|[![pause480-2](old-pause480-2.png)](old-pause480-2.png)|[![pause480-2](pause480-2.png)](pause480-2.png)|

## 退光后的裂纹

第一排重复同向命中，第二排切换方向，第三排 1000 耐久每次扣 1。前两排从 12 到 0，受击与退光分开观察。

| 耐久 | rc1 退光 | rc2 峰值 | rc2 退光 |
|---|---|---|---|
|12|[![hp0-12](old-hp0-12.png)](old-hp0-12.png)|未受击|[![hp0-12](hp0-12.png)](hp0-12.png)|
|11|[![hp0-11](old-hp0-11.png)](old-hp0-11.png)|[![hit0-11](hit0-11.png)](hit0-11.png)|[![hp0-11](hp0-11.png)](hp0-11.png)|
|10|[![hp0-10](old-hp0-10.png)](old-hp0-10.png)|[![hit0-10](hit0-10.png)](hit0-10.png)|[![hp0-10](hp0-10.png)](hp0-10.png)|
|6|[![hp0-6](old-hp0-6.png)](old-hp0-6.png)|[![hit0-6](hit0-6.png)](hit0-6.png)|[![hp0-6](hp0-6.png)](hp0-6.png)|
|1|[![hp0-1](old-hp0-1.png)](old-hp0-1.png)|[![hit0-1](hit0-1.png)](hit0-1.png)|[![hp0-1](hp0-1.png)](hp0-1.png)|
|0|[![hp0-0](old-hp0-0.png)](old-hp0-0.png)|[![hit0-0](hit0-0.png)](hit0-0.png)|[![hp0-0](hp0-0.png)](hp0-0.png)|

| 星尘 | 余烬 | 极光 | 空境 |
|---|---|---|---|
|[![hp1-1](hp1-1.png)](hp1-1.png)|[![hp2-1](hp2-1.png)](hp2-1.png)|[![hp3-1](hp3-1.png)](hp3-1.png)|[![hp4-1](hp4-1.png)](hp4-1.png)|

## 球数阈值与回落

| rc1 | rc2 |
|---|---|
|[![balls1](old-balls1.png)](old-balls1.png)|[![balls1](balls1.png)](balls1.png)|
|[![balls23](old-balls23.png)](old-balls23.png)|[![balls23](balls23.png)](balls23.png)|
|[![balls24](old-balls24.png)](old-balls24.png)|[![balls24](balls24.png)](balls24.png)|
|[![balls25](old-balls25.png)](old-balls25.png)|[![balls25](balls25.png)](balls25.png)|
|[![balls26](old-balls26.png)](old-balls26.png)|[![balls26](balls26.png)](balls26.png)|
|[![balls64](old-balls64.png)](old-balls64.png)|[![balls64](balls64.png)](balls64.png)|
|[![balls65](old-balls65.png)](old-balls65.png)|[![balls65](balls65.png)](balls65.png)|
|[![balls100](old-balls100.png)](old-balls100.png)|[![balls100](balls100.png)](balls100.png)|
|[![balls170](old-balls170.png)](old-balls170.png)|[![balls170](balls170.png)](balls170.png)|

| 24 | 25 | 回到 24 |
|---|---|---|
|[![step24-19-0](step24-19-0.png)](step24-19-0.png)|[![step25-19-82](step25-19-82.png)](step25-19-82.png)|[![step24-19-96](step24-19-96.png)](step24-19-96.png)|

| 横扫 | 退光后 | 低档分裂 | 减少动态 |
|---|---|---|---|
|[![row](row.png)](row.png)|[![row-after](row-after.png)](row-after.png)|[![split58](split58.png)](split58.png)|[![quiet](quiet.png)](quiet.png)|

## 灰度与 Web 触摸模拟

| 灰度 | 竖屏 | 暂停 |
|---|---|---|
|[![gray](gray.png)](gray.png)|[![localtall](localtall.png)](localtall.png)|[![localpause](localpause.png)](localpause.png)|

