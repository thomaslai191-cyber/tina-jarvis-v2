#!/usr/bin/env python3
"""
TINA Bridge - Windows 控制桥接服务
=====================================
Flask 服务器，让 TINA App 能够控制 Windows 电脑

运行方式:
    python tina_bridge.py

API 端点:
    GET  /status              - 服务状态
    GET  /screenshot          - 截图
    GET  /clipboard           - 读取剪贴板
    POST /clipboard           - 写入剪贴板
    POST /key                 - 发送按键
    POST /mouse/move          - 移动鼠标
    POST /mouse/click         - 点击鼠标
    POST /window/list         - 列出窗口
    POST /window/activate     - 激活窗口
    POST /media/play          - 媒体播放/暂停
    POST /media/volume        - 音量控制
    GET  /system/info         - 系统信息
    POST /process/start       - 启动程序
    POST /file/open           - 打开文件/文件夹
    GET  /discover            - 发现协议（用于 TINA App 查找）

Author: TINA Team
Version: 1.0.0
"""

import os
import sys
import json
import base64
import socket
import logging
import platform
import subprocess
from datetime import datetime
from io import BytesIO
from functools import wraps

from flask import Flask, request, jsonify, Response
from flask_cors import CORS

# 配置日志
logging.basicConfig(
    level=logging.INFO,
    format='%(asctime)s - %(levelname)s - %(message)s',
    handlers=[
        logging.FileHandler('tina_bridge.log', encoding='utf-8'),
        logging.StreamHandler()
    ]
)
logger = logging.getLogger(__name__)

app = Flask(__name__)
CORS(app)  # 允许跨域访问

# ============================================================================
# 平台检查
# ============================================================================

IS_WINDOWS = platform.system() == 'Windows'

if IS_WINDOWS:
    try:
        import pyautogui
        import win32clipboard
        import win32con
        import win32gui
        import win32process
        import win32api
        from PIL import Image
        PYAUTOGUI_AVAILABLE = True
        WIN32_AVAILABLE = True
        logger.info('Windows API (pyautogui, win32clipboard, win32gui) 已加载')
    except ImportError as e:
        logger.warning(f'Windows 专用库未安装: {e}')
        PYAUTOGUI_AVAILABLE = False
        WIN32_AVAILABLE = False
else:
    PYAUTOGUI_AVAILABLE = False
    WIN32_AVAILABLE = False
    logger.warning('非 Windows 系统，部分功能不可用')


# ============================================================================
# 工具函数
# ============================================================================

def require_windows(f):
    """装饰器：检查是否为 Windows 系统"""
    @wraps(f)
    def decorated_function(*args, **kwargs):
        if not IS_WINDOWS:
            return jsonify({'success': False, 'error': '此功能仅在 Windows 上可用'}), 400
        return f(*args, **kwargs)
    return decorated_function


def require_library(lib_name):
    """装饰器：检查所需库是否可用"""
    def decorator(f):
        @wraps(f)
        def decorated_function(*args, **kwargs):
            if not globals().get(f'{lib_name.upper()}_AVAILABLE'):
                return jsonify({'success': False, 'error': f'需要 {lib_name} 库'}), 400
            return f(*args, **kwargs)
        return decorated_function
    return decorator


def json_response(data, success=True, **kwargs):
    """统一 JSON 响应格式"""
    response = {'success': success, 'timestamp': datetime.now().isoformat(), **kwargs}
    response.update(data if isinstance(data, dict) else {'data': data})
    return jsonify(response)


def get_local_ip():
    """获取本机局域网 IP"""
    try:
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.connect(("8.8.8.8", 80))
        ip = s.getsockname()[0]
        s.close()
        return ip
    except Exception:
        return '127.0.0.1'


# ============================================================================
# 状态与发现
# ============================================================================

@app.route('/status', methods=['GET'])
def get_status():
    """获取服务状态"""
    return json_response({
        'status': 'running',
        'service': 'TINA Bridge',
        'version': '1.0.0',
        'platform': platform.system(),
        'hostname': socket.gethostname(),
        'ip': get_local_ip(),
        'features': {
            'screenshot': PYAUTOGUI_AVAILABLE,
            'clipboard': WIN32_AVAILABLE,
            'mouse': PYAUTOGUI_AVAILABLE,
            'keyboard': PYAUTOGUI_AVAILABLE,
            'windows': WIN32_AVAILABLE,
            'media': PYAUTOGUI_AVAILABLE,
        }
    })


@app.route('/discover', methods=['GET'])
def discover():
    """发现协议 - 返回服务信息"""
    return json_response({
        'service': 'TINA Bridge',
        'version': '1.0.0',
        'platform': 'Windows',
        'ip': get_local_ip(),
        'port': 8766,
        'endpoints': [
            '/status', '/screenshot', '/clipboard', '/key',
            '/mouse/move', '/mouse/click', '/window/list',
            '/window/activate', '/media/play', '/media/volume',
            '/system/info', '/process/start', '/file/open'
        ]
    })


# ============================================================================
# 截图功能
# ============================================================================

@app.route('/screenshot', methods=['GET'])
@require_library('pyautogui')
def take_screenshot():
    """截图"""
    try:
        # 可选参数：区域裁剪
        region = request.args.get('region')  # x,y,width,height
        if region:
            x, y, w, h = map(int, region.split(','))
            img = pyautogui.screenshot(region=(x, y, w, h))
        else:
            img = pyautogui.screenshot()

        # 转换为 base64
        buffer = BytesIO()
        img.save(buffer, format='PNG')
        img_base64 = base64.b64encode(buffer.getvalue()).decode('utf-8')

        # 可选：返回缩略图
        thumbnail = request.args.get('thumbnail', 'false').lower() == 'true'
        if thumbnail:
            img.thumbnail((400, 300))
            buffer = BytesIO()
            img.save(buffer, format='PNG')
            img_base64 = base64.b64encode(buffer.getvalue()).decode('utf-8')

        return json_response({'image': img_base64, 'format': 'png'})
    except Exception as e:
        logger.error(f'截图失败: {e}')
        return json_response({'error': str(e)}, success=False)


# ============================================================================
# 剪贴板
# ============================================================================

@app.route('/clipboard', methods=['GET'])
@require_windows
def get_clipboard():
    """读取剪贴板"""
    try:
        win32clipboard.OpenClipboard()
        if win32clipboard.IsClipboardFormatAvailable(win32clipboard.CF_TEXT):
            data = win32clipboard.GetClipboardData(win32clipboard.CF_TEXT)
        elif win32clipboard.IsClipboardFormatAvailable(win32clipboard.CF_UNICODETEXT):
            data = win32clipboard.GetClipboardData(win32clipboard.CF_UNICODETEXT)
        else:
            data = ''
        win32clipboard.CloseClipboard()
        return json_response({'text': data, 'format': 'text'})
    except Exception as e:
        logger.error(f'读取剪贴板失败: {e}')
        return json_response({'error': str(e)}, success=False)


@app.route('/clipboard', methods=['POST'])
@require_windows
def set_clipboard():
    """写入剪贴板"""
    try:
        data = request.json.get('text', '')
        win32clipboard.OpenClipboard()
        win32clipboard.EmptyClipboard()
        win32clipboard.SetClipboardData(win32clipboard.CF_UNICODETEXT, data)
        win32clipboard.CloseClipboard()
        return json_response({'text': data})
    except Exception as e:
        logger.error(f'写入剪贴板失败: {e}')
        return json_response({'error': str(e)}, success=False)


# ============================================================================
# 键盘控制
# ============================================================================

@app.route('/key', methods=['POST'])
@require_library('pyautogui')
def send_key():
    """发送按键"""
    try:
        key = request.json.get('key')
        presses = request.json.get('presses', 1)

        if not key:
            return json_response({'error': '缺少 key 参数'}, success=False)

        # 单键按键
        if presses == 1:
            pyautogui.press(key)
        else:
            pyautogui.press(key, presses=presses)

        return json_response({'key': key, 'presses': presses})
    except Exception as e:
        logger.error(f'发送按键失败: {e}')
        return json_response({'error': str(e)}, success=False)


@app.route('/key/combo', methods=['POST'])
@require_library('pyautogui')
def send_key_combo():
    """发送组合键"""
    try:
        keys = request.json.get('keys', [])
        if not keys:
            return json_response({'error': '缺少 keys 参数'}, success=False)

        pyautogui.hotkey(*keys)
        return json_response({'keys': keys})
    except Exception as e:
        logger.error(f'发送组合键失败: {e}')
        return json_response({'error': str(e)}, success=False)


# ============================================================================
# 鼠标控制
# ============================================================================

@app.route('/mouse/move', methods=['POST'])
@require_library('pyautogui')
def move_mouse():
    """移动鼠标"""
    try:
        x = request.json.get('x')
        y = request.json.get('y')
        duration = request.json.get('duration', 0)

        if x is None or y is None:
            return json_response({'error': '缺少 x 或 y 参数'}, success=False)

        pyautogui.moveTo(int(x), int(y), duration=duration)
        return json_response({'x': x, 'y': y, 'duration': duration})
    except Exception as e:
        logger.error(f'移动鼠标失败: {e}')
        return json_response({'error': str(e)}, success=False)


@app.route('/mouse/click', methods=['POST'])
@require_library('pyautogui')
def click_mouse():
    """点击鼠标"""
    try:
        x = request.json.get('x')
        y = request.json.get('y')
        button = request.json.get('button', 'left')
        clicks = request.json.get('clicks', 1)

        # 如果提供坐标，先移动
        if x is not None and y is not None:
            pyautogui.moveTo(int(x), int(y))

        # 执行点击
        if clicks == 1:
            pyautogui.click(button=button)
        else:
            pyautogui.click(clicks=clicks, button=button)

        return json_response({'x': x, 'y': y, 'button': button, 'clicks': clicks})
    except Exception as e:
        logger.error(f'点击鼠标失败: {e}')
        return json_response({'error': str(e)}, success=False)


@app.route('/mouse/scroll', methods=['POST'])
@require_library('pyautogui')
def scroll_mouse():
    """鼠标滚轮"""
    try:
        clicks = request.json.get('clicks', 0)
        x = request.json.get('x')
        y = request.json.get('y')

        if x is not None and y is not None:
            pyautogui.moveTo(int(x), int(y))

        pyautogui.scroll(clicks)
        return json_response({'clicks': clicks, 'x': x, 'y': y})
    except Exception as e:
        logger.error(f'滚轮失败: {e}')
        return json_response({'error': str(e)}, success=False)


# ============================================================================
# 窗口管理
# ============================================================================

@app.route('/window/list', methods=['GET'])
@require_windows
def list_windows():
    """列出所有窗口"""
    try:
        windows = []

        def callback(hwnd, _):
            if win32gui.IsWindowVisible(hwnd):
                title = win32gui.GetWindowText(hwnd)
                if title:
                    _, _, (x, y, w, h) = win32gui.GetWindowRect(hwnd), None, None, None
                    rect = win32gui.GetWindowRect(hwnd)
                    windows.append({
                        'hwnd': hwnd,
                        'title': title,
                        'rect': {
                            'left': rect[0], 'top': rect[1],
                            'right': rect[2], 'bottom': rect[3]
                        }
                    })

        win32gui.EnumWindows(callback, None)
        return json_response({'windows': windows})
    except Exception as e:
        logger.error(f'列出窗口失败: {e}')
        return json_response({'error': str(e)}, success=False)


@app.route('/window/activate', methods=['POST'])
@require_windows
def activate_window():
    """激活窗口"""
    try:
        hwnd = request.json.get('hwnd')
        title = request.json.get('title')

        if hwnd:
            win32gui.ShowWindow(int(hwnd), win32con.SW_RESTORE)
            win32gui.SetForegroundWindow(int(hwnd))
        elif title:
            # 查找标题匹配的窗口
            def callback(hwnd, _):
                if win32gui.IsWindowVisible(hwnd) and title.lower() in win32gui.GetWindowText(hwnd).lower():
                    win32gui.ShowWindow(hwnd, win32con.SW_RESTORE)
                    win32gui.SetForegroundWindow(hwnd)
                    return False
                return True

            win32gui.EnumWindows(callback, None)
        else:
            return json_response({'error': '缺少 hwnd 或 title 参数'}, success=False)

        return json_response({'hwnd': hwnd, 'title': title})
    except Exception as e:
        logger.error(f'激活窗口失败: {e}')
        return json_response({'error': str(e)}, success=False)


@app.route('/window/minimize', methods=['POST'])
@require_windows
def minimize_window():
    """最小化窗口"""
    try:
        hwnd = request.json.get('hwnd')
        if hwnd:
            win32gui.ShowWindow(int(hwnd), win32con.SW_MINIMIZE)
        return json_response({'hwnd': hwnd})
    except Exception as e:
        logger.error(f'最小化窗口失败: {e}')
        return json_response({'error': str(e)}, success=False)


@app.route('/window/maximize', methods=['POST'])
@require_windows
def maximize_window():
    """最大化窗口"""
    try:
        hwnd = request.json.get('hwnd')
        if hwnd:
            win32gui.ShowWindow(int(hwnd), win32con.SW_MAXIMIZE)
        return json_response({'hwnd': hwnd})
    except Exception as e:
        logger.error(f'最大化窗口失败: {e}')
        return json_response({'error': str(e)}, success=False)


@app.route('/window/close', methods=['POST'])
@require_windows
def close_window():
    """关闭窗口"""
    try:
        hwnd = request.json.get('hwnd')
        if hwnd:
            win32gui.PostMessage(int(hwnd), win32con.WM_CLOSE, 0, 0)
        return json_response({'hwnd': hwnd})
    except Exception as e:
        logger.error(f'关闭窗口失败: {e}')
        return json_response({'error': str(e)}, success=False)


# ============================================================================
# 媒体控制
# ============================================================================

@app.route('/media/play', methods=['POST'])
@require_library('pyautogui')
def media_play():
    """媒体播放/暂停"""
    try:
        pyautogui.press('playpause')
        return json_response({'action': 'playpause'})
    except Exception as e:
        logger.error(f'媒体控制失败: {e}')
        return json_response({'error': str(e)}, success=False)


@app.route('/media/next', methods=['POST'])
@require_library('pyautogui')
def media_next():
    """下一曲"""
    try:
        pyautogui.press('nexttrack')
        return json_response({'action': 'next'})
    except Exception as e:
        logger.error(f'媒体控制失败: {e}')
        return json_response({'error': str(e)}, success=False)


@app.route('/media/prev', methods=['POST'])
@require_library('pyautogui')
def media_prev():
    """上一曲"""
    try:
        pyautogui.press('prevtrack')
        return json_response({'action': 'prev'})
    except Exception as e:
        logger.error(f'媒体控制失败: {e}')
        return json_response({'error': str(e)}, success=False)


@app.route('/media/volume', methods=['POST'])
@require_library('pyautogui')
def set_volume():
    """音量控制"""
    try:
        action = request.json.get('action', 'get')  # up, down, mute, set
        level = request.json.get('level', 0)  # 0-100 for set

        if action == 'up':
            for _ in range(5):
                pyautogui.press('volumeup')
        elif action == 'down':
            for _ in range(5):
                pyautogui.press('volumedown')
        elif action == 'mute':
            pyautogui.press('volumemute')
        elif action == 'set':
            # 计算需要点击的次数
            current = get_current_volume()
            diff = level - current
            if diff > 0:
                for _ in range(abs(diff) // 2):
                    pyautogui.press('volumeup')
            elif diff < 0:
                for _ in range(abs(diff) // 2):
                    pyautogui.press('volumedown')

        return json_response({'action': action, 'level': level})
    except Exception as e:
        logger.error(f'音量控制失败: {e}')
        return json_response({'error': str(e)}, success=False)


def get_current_volume():
    """获取当前音量（简化的内部函数）"""
    try:
        # 这是简化的，实际需要使用 Windows API
        return 50
    except Exception:
        return 50


# ============================================================================
# 系统信息
# ============================================================================

@app.route('/system/info', methods=['GET'])
def get_system_info():
    """获取系统信息"""
    try:
        info = {
            'platform': platform.system(),
            'platform_version': platform.version(),
            'architecture': platform.machine(),
            'processor': platform.processor(),
            'hostname': socket.gethostname(),
            'ip': get_local_ip(),
            'python_version': platform.python_version(),
        }

        if IS_WINDOWS:
            try:
                import psutil
                info.update({
                    'cpu_percent': psutil.cpu_percent(),
                    'memory_percent': psutil.virtual_memory().percent,
                    'disk_percent': psutil.disk_usage('C:\\').percent,
                })
            except ImportError:
                pass

        return json_response(info)
    except Exception as e:
        logger.error(f'获取系统信息失败: {e}')
        return json_response({'error': str(e)}, success=False)


@app.route('/system/sleep', methods=['POST'])
@require_windows
def system_sleep():
    """系统睡眠"""
    try:
        # Windows 睡眠命令
        subprocess.run(['rundll32.exe', 'powrprof.dll,SetSuspendState', '0', '1', '0'])
        return json_response({'action': 'sleep'})
    except Exception as e:
        logger.error(f'系统睡眠失败: {e}')
        return json_response({'error': str(e)}, success=False)


@app.route('/system/shutdown', methods=['POST'])
@require_windows
def system_shutdown():
    """系统关机"""
    try:
        subprocess.run(['shutdown', '/s', '/t', '30'])
        return json_response({'action': 'shutdown'})
    except Exception as e:
        logger.error(f'系统关机失败: {e}')
        return json_response({'error': str(e)}, success=False)


@app.route('/system/restart', methods=['POST'])
@require_windows
def system_restart():
    """系统重启"""
    try:
        subprocess.run(['shutdown', '/r', '/t', '30'])
        return json_response({'action': 'restart'})
    except Exception as e:
        logger.error(f'系统重启失败: {e}')
        return json_response({'error': str(e)}, success=False)


# ============================================================================
# 进程管理
# ============================================================================

@app.route('/process/start', methods=['POST'])
@require_windows
def start_process():
    """启动程序"""
    try:
        path = request.json.get('path')
        args = request.json.get('args', [])
        cwd = request.json.get('cwd')

        if not path:
            return json_response({'error': '缺少 path 参数'}, success=False)

        cmd = [path] + args
        subprocess.Popen(cmd, cwd=cwd)
        return json_response({'path': path, 'args': args})
    except Exception as e:
        logger.error(f'启动进程失败: {e}')
        return json_response({'error': str(e)}, success=False)


# ============================================================================
# 文件操作
# ============================================================================

@app.route('/file/open', methods=['POST'])
@require_windows
def open_file():
    """打开文件或文件夹"""
    try:
        path = request.json.get('path')
        if not path:
            return json_response({'error': '缺少 path 参数'}, success=False)

        if os.path.isdir(path):
            os.startfile(path)
        else:
            os.startfile(path)

        return json_response({'path': path})
    except Exception as e:
        logger.error(f'打开文件失败: {e}')
        return json_response({'error': str(e)}, success=False)


@app.route('/file/explorer', methods=['POST'])
@require_windows
def open_explorer():
    """用资源管理器打开"""
    try:
        path = request.json.get('path', '')
        subprocess.Popen(['explorer', path])
        return json_response({'path': path})
    except Exception as e:
        logger.error(f'打开资源管理器失败: {e}')
        return json_response({'error': str(e)}, success=False)


# ============================================================================
# 错误处理
# ============================================================================

@app.errorhandler(404)
def not_found(error):
    return json_response({'error': '端点不存在'}, success=False), 404


@app.errorhandler(500)
def internal_error(error):
    logger.error(f'服务器内部错误: {error}')
    return json_response({'error': '服务器内部错误'}, success=False), 500


# ============================================================================
# 主函数
# ============================================================================

def main():
    """主函数"""
    port = 8766
    host = '0.0.0.0'

    logger.info('='*60)
    logger.info('TINA Bridge - Windows 控制桥接服务')
    logger.info('='*60)
    logger.info(f'服务地址: http://{get_local_ip()}:{port}')
    logger.info(f'平台: {platform.system()}')
    logger.info(f'功能:')
    logger.info(f'  - 截图: {PYAUTOGUI_AVAILABLE}')
    logger.info(f'  - 剪贴板: {WIN32_AVAILABLE}')
    logger.info(f'  - 鼠标/键盘: {PYAUTOGUI_AVAILABLE}')
    logger.info(f'  - 窗口管理: {WIN32_AVAILABLE}')
    logger.info('='*60)
    logger.info('按 Ctrl+C 停止服务')
    logger.info('='*60)

    app.run(host=host, port=port, debug=False, threaded=True)


if __name__ == '__main__':
    main()
