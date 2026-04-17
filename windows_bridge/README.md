# TINA Bridge - Windows 控制桥接服务

让 TINA App 能够远程控制 Windows 电脑。

## 安装

### 1. 安装 Python 依赖

```bash
pip install flask flask-cors pyautogui pillow pywin32 psutil
```

或者使用 requirements.txt:

```bash
pip install -r requirements.txt
```

### 2. 运行服务

```bash
python tina_bridge.py
```

服务将在 `http://localhost:8766` 启动。

## API 端点

| 方法 | 端点 | 说明 |
|------|------|------|
| GET | `/status` | 服务状态 |
| GET | `/discover` | 发现协议 |
| GET | `/screenshot` | 截图 |
| GET | `/clipboard` | 读取剪贴板 |
| POST | `/clipboard` | 写入剪贴板 |
| POST | `/key` | 发送按键 |
| POST | `/key/combo` | 发送组合键 |
| POST | `/mouse/move` | 移动鼠标 |
| POST | `/mouse/click` | 点击鼠标 |
| POST | `/mouse/scroll` | 滚轮滚动 |
| GET | `/window/list` | 列出窗口 |
| POST | `/window/activate` | 激活窗口 |
| POST | `/window/minimize` | 最小化窗口 |
| POST | `/window/maximize` | 最大化窗口 |
| POST | `/window/close` | 关闭窗口 |
| POST | `/media/play` | 播放/暂停 |
| POST | `/media/next` | 下一曲 |
| POST | `/media/prev` | 上一曲 |
| POST | `/media/volume` | 音量控制 |
| GET | `/system/info` | 系统信息 |
| POST | `/system/sleep` | 系统睡眠 |
| POST | `/system/shutdown` | 系统关机 |
| POST | `/system/restart` | 系统重启 |
| POST | `/process/start` | 启动程序 |
| POST | `/file/open` | 打开文件/文件夹 |

## 使用示例

### Python 调用

```python
import requests

# 截图
resp = requests.get('http://localhost:8766/screenshot')
data = resp.json()
if data['success']:
    print(data['data']['image'])  # base64 编码的图片

# 读取剪贴板
resp = requests.get('http://localhost:8766/clipboard')
print(resp.json()['data']['text'])

# 写入剪贴板
requests.post('http://localhost:8766/clipboard', json={'text': 'Hello TINA!'})

# 发送按键
requests.post('http://localhost:8766/key', json={'key': 'volumeup'})

# 发送组合键
requests.post('http://localhost:8766/key/combo', json={'keys': ['ctrl', 'c']})

# 移动鼠标
requests.post('http://localhost:8766/mouse/move', json={'x': 100, 'y': 200})

# 点击
requests.post('http://localhost:8766/mouse/click', json={'x': 100, 'y': 200, 'button': 'left'})

# 打开文件
requests.post('http://localhost:8766/file/open', json={'path': 'D:\\Documents'})
```

### Flutter App 调用

```dart
import 'package:http/http.dart' as http;
import 'dart:convert';

class TinaBridge {
  static const String baseUrl = 'http://192.168.1.100:8766'; // 电脑 IP

  // 截图
  Future<String?> takeScreenshot() async {
    final resp = await http.get(Uri.parse('$baseUrl/screenshot'));
    final data = jsonDecode(resp.body);
    if (data['success']) {
      return data['data']['image'];
    }
    return null;
  }

  // 发送命令
  Future<bool> sendCommand(String endpoint, Map<String, dynamic> body) async {
    final resp = await http.post(
      Uri.parse('$baseUrl$endpoint'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(body),
    );
    final data = jsonDecode(resp.body);
    return data['success'] ?? false;
  }
}
```

## 网络发现

TINA App 可以通过以下方式自动发现桥接服务：

1. **mDNS/Bonjour**: 服务支持 mDNS 发现，主机名为 `tina-bridge.local`
2. **HTTP 发现**: TINA App 先发送广播 UDP 包到 8767 端口，服务会回复自己的信息
3. **手动配置**: 用户在 TINA App 设置中输入 `http://<电脑IP>:8766`

## 开机自启

将 `tina_bridge.py` 添加到 Windows 启动项：

1. 按 `Win + R`，输入 `shell:startup`
2. 创建一个快捷方式指向 `pythonw.exe tina_bridge.py`

或者使用任务计划程序：

```powershell
schtasks /create /tn "TINA Bridge" /tr "pythonw.exe C:\path\to\tina_bridge.py" /sc onlogon
```

## 注意事项

- 防火墙需要允许 8766 端口的入站连接
- 某些功能（如系统关机）需要管理员权限
- 截图功能会捕获整个屏幕，包括敏感信息

## 故障排除

### 截图是黑屏
某些全屏应用可能无法被捕获，这是 Windows 安全限制。

### 权限错误
以管理员身份运行 `tina_bridge.py`。

### 找不到服务
检查防火墙设置，确保 8766 端口未被阻止。
