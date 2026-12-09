# RA6M5 + DAP-Link 在 VS Code 下完整配置指南（编译 / 烧录 / 调试 / 函数跳转）

> **这份文档写给谁**：把本文连同工程一起发给朋友，朋友把本文交给 AI（或自己照做），就能在**另一台 Windows 电脑**上把 RA6M5 的「编译、烧录、调试、F12 跳转」全部配通。
>
> **适用硬件**：大山派 DShanMCU-RA6M5 V4.0（板载 CH547F 做 DAP-Link），或任何**板载 CMSIS-DAP / DAP-Link 调试器**的 RA6M5 板子。
>
> **适用工程**：Renesas RASC / e2studio 导出的 **CMake + Ninja + GCC** 工程（本工程的 `foccar` 就是这种）。

---

## 0. 给 AI 的执行摘要（先看这段）

按顺序做，每步都有「成功判据」。任何一步失败，跳到第 8 节查表。

1. 装工具链（第 2.1 节）→ 2. 装 pyocd（2.2）→ 3. 装 VS Code 扩展（2.3）
2. 用 `pyocd list` 确认能识别调试器（2.4）
3. 把第 4 节的 5 个配置文件放到位
4. 编译：`cmake --build build/Debug`
5. 烧录：`python -m pyocd flash -t r7fa6m5bf build\Debug\foccar.elf`
6. 调试：VS Code 按 `F5`
7. 验证 F12 跳转（第 7 节）

**三个最容易踩的坑**（第 5 节有详细说明）：
- pyocd 0.45 的启动日志和 cortex-debug 期望的不一样 → 必须加 `overrideGDBServerStartedRegex`
- ARM GNU Toolchain 15.2 自带的 gdb 16.3 在 Windows 管道下会全缓冲 → MI2 交互卡死，**必须换 Renesas 自带的 13.2 gdb**
- 装了 clangd 扩展会和 C/C++ 扩展抢 IntelliSense → F12 失效，**必须禁用 clangd**

---

## 1. 环境前提

| 项 | 要求 | 本机实测值 |
|---|---|---|
| 操作系统 | Windows 10 / 11 | Windows 11 |
| VS Code | 任意较新版本 | 1.9x |
| Renesas FSP | v6.5.0（自带 e2studio、RASC、ARM GCC 13.2） | `C:\Renesas\RA\e2studio_v2026-04.2_fsp_v6.5.0` |
| CMake | ≥ 3.20 | 由 e2studio/FSP 附带或单独安装 |
| Ninja | 任意 | 同上 |
| Python | 3.9+（装 pyocd 用） | 3.11 |
| pyocd | 0.45.x（实测 0.45.1） | `pip install pyocd` |
| 调试器 | 板载 DAP-Link（CMSIS-DAP） | CH547F，USB 接板子 J1 |

**硬件连接**：Type-C 线插板子上的 **J1（Debug UART/DAP）** 口，另一头接电脑。板子上电后，设备管理器里应出现 **WCH CMSIS-DAP**（VID `1a86`，PID `8012` 之类）。

---

## 2. 一次性安装与检查

### 2.1 工具链

1. 装 **Renesas FSP / e2studio**（官网 RA 页面下载安装包，勾选 FSP + GCC 工具链）。
   默认安装到 `C:\Renesas\RA\e2studio_v<版本>_fsp_v<版本>\`。
2. 确认编译器存在：

```powershell
& "C:\Renesas\RA\e2studio_v2026-04.2_fsp_v6.5.0\toolchains\gcc_arm\13.2.rel1\bin\arm-none-eabi-gcc.exe" --version
```

成功判据：打印 `arm-none-eabi-gcc (GNU Arm Embedded Toolchain 13.2.rel1 ...) 13.2.1 ...`。

3. 把工具链目录加进系统环境变量 `ARM_GCC_TOOLCHAIN_PATH`（RASC 生成的 CMakeLists 依赖它）：

```powershell
[Environment]::SetEnvironmentVariable(
  "ARM_GCC_TOOLCHAIN_PATH",
  "C:\Renesas\RA\e2studio_v2026-04.2_fsp_v6.5.0\toolchains\gcc_arm\13.2.rel1\bin",
  "User")
```

> 改完要**重开终端 / 重启 VS Code** 才生效。

### 2.2 pyocd

```powershell
python -m pip install --upgrade pyocd
python -m pyocd --version
```

成功判据：输出 `0.45.x` 之类的版本号。安装后 `pyocd.exe` 在
`C:\Users\<用户名>\AppData\Roaming\Python\Python311\Scripts\pyocd.exe`。

### 2.3 VS Code 扩展

必须装这三个：

| 扩展 ID | 用途 |
|---|---|
| `ms-vscode.cpptools` | C/C++ IntelliSense、F12 跳转 |
| `marus25.cortex-debug` | GDB 调试前端（实测 1.12.1） |
| `ms-vscode.cmake-tools` | CMake 构建集成（RASC 工程本来就用它） |

**可选但会捣乱的**：

| 扩展 ID | 说明 |
|---|---|
| `llvm-vs-code-extensions.vscode-clangd` | **如果装了，必须禁用**，否则它会接管 C/C++ 的 IntelliSense，导致 F12 没反应 |
| `Renesas.renesas-hardware` | RA 官方调试扩展，只支持 E2/E2 Lite/J-Link，**不支持板载 DAP-Link**，留着不影响，但调试配置不要选它 |

禁用 clangd 的命令行方式（或直接在扩展面板里点「禁用」）：

```powershell
# 看当前禁用列表
code --list-extensions --show-versions
```

### 2.4 确认调试器能被识别

```powershell
python -m pyocd list
```

**成功判据**：出现类似下面的一行，且 `Board` 或 `Probe` 里带 `DAPLink` / `CMSIS-DAP`：

```
  #   Probe/Board                          Unique ID
  0   wch.cn WCH CMSIS-DAP                 0001A0000001
```

如果列表为空：
- 换一根**能传数据**的 Type-C 线（很多线只有充电功能）
- 检查设备管理器里有没有带感叹号的设备
- 板子上的调试芯片（CH547F）需要驱动，本项目资料包里 `7_相关驱动\CH343SER.EXE` 只在「电脑识别不到板子」时才需要装

---

## 3. 工程结构说明

RASC 导出的 CMake 工程长这样（`foccar` 为工程名）：

```
foccar/
├── CMakeLists.txt              # RASC 生成，末尾有自动源文件扫描（见 4.5）
├── configuration.xml           # FSP 配置，RASC 用它生成代码
├── cmake/
│   ├── GeneratedSrc.cmake      # RASC 生成：源文件列表、add_executable
│   ├── GeneratedCfg.cmake      # RASC 生成：编译选项、宏、链接脚本
│   ├── Config.cmake            # 工具链、优化等级
│   └── prebuild.cmake          # 构建前跑 RASC 重新生成
├── src/
│   └── new_thread0_entry.c     # 用户代码放这里
├── ra/                         # FSP 源码（只读，别改）
├── ra_gen/                     # RASC 生成的代码（别手改）
├── build/
│   └── Debug/                  # 构建产物
│       ├── foccar.elf          # 烧录/调试用的就是这个
│       ├── foccar.srec
│       └── compile_commands.json   # IntelliSense 用
└── .vscode/
    ├── launch.json             # 调试配置（第 4.1 节）
    ├── tasks.json              # 烧录任务（第 4.2 节）
    ├── settings.json           # CMake/IntelliSense 设置（第 4.3 节）
    └── c_cpp_properties.json   # IntelliSense（第 4.4 节）
```

**关键事实**：
- `build/Debug/foccar.elf` 是唯一的烧录目标；**pyocd 0.45 不支持 `.srec`**，别拿 `.srec` 去烧
- `GeneratedSrc.cmake` 用 `file(GLOB_RECURSE)` 收录 `ra/`、`src/`、`ra_gen/` 下的源文件，**没有 `CONFIGURE_DEPENDS`**，所以新建的 `.c` 文件不会自动进构建，必须靠 `CMakeLists.txt` 末尾那段（4.5）兜底

---

## 4. 配置文件全文

> **替换清单**（下面的配置直接照抄，只改这四处）：
>
> | 原文 | 换成 |
> |---|---|
> | `C:/aWorkspace/foc-car/foccar` | 你自己的工程根目录 |
> | `foccar.elf` | 你自己的工程名 + `.elf`（RASC 工程名就是 `${PROJECT_NAME}`） |
> | `C:/Users/wyp20/AppData/Roaming/Python/Python311/Scripts/pyocd.exe` | 你自己执行 `python -m pip show -f pyocd` 后看到的 `pyocd.exe` 路径 |
> | `e2studio_v2026-04.2_fsp_v6.5.0` | 你装的 FSP/e2studio 版本号 |

### 4.1 `.vscode/launch.json`

```json
{
  "version": "0.2.0",
  "configurations": [
    {
      "name": "DAP-Link 下载并调试 (pyOCD)",
      "type": "cortex-debug",
      "request": "launch",
      "servertype": "pyocd",
      "cwd": "${workspaceFolder}",
      "executable": "${workspaceFolder}/build/Debug/foccar.elf",
      "targetId": "r7fa6m5bf",
      "pyocdPath": "C:/Users/wyp20/AppData/Roaming/Python/Python311/Scripts/pyocd.exe",
      "armToolchainPath": "C:/Renesas/RA/e2studio_v2026-04.2_fsp_v6.5.0/toolchains/gcc_arm/13.2.rel1/bin",
      "overrideGDBServerStartedRegex": "GDB server listening on port \\d+",
      "preLaunchTask": "Build Project",
      "runToEntryPoint": "main",
      "showDevDebugOutput": "none"
    },
    {
      "name": "DAP-Link 附加调试 (不烧录)",
      "type": "cortex-debug",
      "request": "attach",
      "servertype": "pyocd",
      "cwd": "${workspaceFolder}",
      "executable": "${workspaceFolder}/build/Debug/foccar.elf",
      "targetId": "r7fa6m5bf",
      "pyocdPath": "C:/Users/wyp20/AppData/Roaming/Python/Python311/Scripts/pyocd.exe",
      "armToolchainPath": "C:/Renesas/RA/e2studio_v2026-04.2_fsp_v6.5.0/toolchains/gcc_arm/13.2.rel1/bin",
      "overrideGDBServerStartedRegex": "GDB server listening on port \\d+",
      "showDevDebugOutput": "none"
    }
  ]
}
```

**几个字段为什么这么写**（不改会踩坑，详见第 5 节）：

- `"servertype": "pyocd"` —— 板载 DAP-Link 走 CMSIS-DAP，pyocd 支持它；Renesas 官方扩展只支持 E2/J-Link。
- `"pyocdPath"` —— 指向 `pyocd.exe` 绝对路径，避免 VS Code 的 PATH 里找不到。
- `"armToolchainPath"` —— **必须指向 Renesas 自带的 13.2 工具链**，不要用 ARM GNU Toolchain 15.2 的（原因见 5.2）。
- `"overrideGDBServerStartedRegex"` —— 覆盖 cortex-debug 的默认正则（原因见 5.1）。
- `"preLaunchTask": "Build Project"` —— F5 前自动编译。
- `"runToEntryPoint": "main"` —— 启动后停在 `main`，方便直接开始调试。

### 4.2 `.vscode/tasks.json`

在 RASC 生成的 tasks.json 末尾，追加两个烧录任务（保留原有的 `Build Project`、`Configure Project` 等）：

```json
    {
      "label": "Flash (编译 + 烧录，不调试)",
      "detail": "Build Project 后通过 DAP-Link 烧录到芯片，烧完自动复位运行",
      "type": "shell",
      "command": "python",
      "args": [
        "-m", "pyocd", "flash",
        "-t", "r7fa6m5bf",
        "${workspaceFolder}/build/Debug/foccar.elf"
      ],
      "dependsOn": ["Build Project"],
      "problemMatcher": [],
      "group": "build",
      "presentation": {
        "reveal": "always",
        "panel": "shared",
        "clear": true
      }
    },
    {
      "label": "Flash Only (只烧录现有 elf，不编译)",
      "detail": "把 build/Debug/foccar.elf 原样烧进芯片，不做编译",
      "type": "shell",
      "command": "python",
      "args": [
        "-m", "pyocd", "flash",
        "-t", "r7fa6m5bf",
        "${workspaceFolder}/build/Debug/foccar.elf"
      ],
      "problemMatcher": [],
      "group": "build",
      "presentation": {
        "reveal": "always",
        "panel": "shared",
        "clear": true
      }
    }
```

> `"type": "shell"` + `"command": "python"` + `"-m", "pyocd"` 这种写法避免依赖 `pyocd.exe` 的 PATH，最稳。

### 4.3 `.vscode/settings.json`

```json
{
  "cmake.configureOnOpen": true,
  "cmake.configureOnEdit": true,
  "cmake.useCMakePresets": "never",
  "cmake.options.statusBarVisibility": "visible",
  "cmake.sourceDirectory": "${workspaceFolder}",
  "cmake.buildDirectory": "${workspaceFolder}/build/${buildType}",
  "cmake.preferredGenerators": ["Ninja", "MinGW Makefiles", "Unix Makefiles"],
  "cmake.copyCompileCommands": "${workspaceFolder}/compile_commands.json",
  "clangd.arguments": [
    "--query-driver=${env:ARM_GCC_TOOLCHAIN_PATH}*",
    "--compile-commands-dir=${workspaceFolder}",
    "--background-index"
  ]
}
```

> `cmake.copyCompileCommands` 让 IntelliSense 能拿到完整的编译参数。
> `clangd.arguments` 只有在**你坚持用 clangd** 时才有意义；本方案用 cpptools，建议直接禁用 clangd（见 5.3）。

### 4.4 `.vscode/c_cpp_properties.json`

```json
{
  "configurations": [
    {
      "name": "RA6M5",
      "compileCommands": "${workspaceFolder}/build/Debug/compile_commands.json",
      "compilerPath": "${env:ARM_GCC_TOOLCHAIN_PATH}/arm-none-eabi-gcc.exe",
      "intelliSenseMode": "gcc-arm",
      "cStandard": "c11",
      "cppStandard": "c++17",
      "browse": {
        "path": [
          "${workspaceFolder}/src",
          "${workspaceFolder}/ra",
          "${workspaceFolder}/ra_gen"
        ],
        "limitSymbolsToIncludedHeaders": false
      }
    }
  ],
  "version": 4
}
```

> **关键**：`compileCommands` 指向 `build/Debug/compile_commands.json`，这个文件在**第一次成功构建后**才会生成。所以顺序是：先编译一次，再指望 F12 能跳。
>
> **不要**写 `"configurationProvider": "ms-vscode.cmake-tools"`，在某些 CMake Tools 版本下它会和 cpptools 抢解析，导致跳转失效。

### 4.5 `CMakeLists.txt` 末尾追加（自动收录新建文件夹）

RASC 的 `GeneratedSrc.cmake` 用的是不带 `CONFIGURE_DEPENDS` 的 glob，新建 `.c` 文件不会自动进构建。在 `CMakeLists.txt` 最后加上这段：

```cmake
# ------------------------------------------------------------------
# 自动收录 src/ 下新增的源文件和子目录（无需手动重跑 CMake）
# ------------------------------------------------------------------
file(GLOB_RECURSE FOCCAR_AUTO_SOURCES CONFIGURE_DEPENDS
    "${CMAKE_CURRENT_SOURCE_DIR}/src/*.c"
    "${CMAKE_CURRENT_SOURCE_DIR}/src/*.cpp"
    "${CMAKE_CURRENT_SOURCE_DIR}/src/*.cc"
    "${CMAKE_CURRENT_SOURCE_DIR}/src/*.cxx"
    "${CMAKE_CURRENT_SOURCE_DIR}/src/*.S"
    "${CMAKE_CURRENT_SOURCE_DIR}/src/*.s"
    "${CMAKE_CURRENT_SOURCE_DIR}/src/*.sx"
    "${CMAKE_CURRENT_SOURCE_DIR}/src/*.asm"
    "${CMAKE_CURRENT_SOURCE_DIR}/src/*.msa"
)

# 新建的子文件夹自动加入头文件搜索路径
file(GLOB_RECURSE FOCCAR_AUTO_DIRS CONFIGURE_DEPENDS LIST_DIRECTORIES true
    "${CMAKE_CURRENT_SOURCE_DIR}/src/*"
)

list(REMOVE_ITEM FOCCAR_AUTO_SOURCES ${EXCLUDED_SOURCE_FILES} ${ALL_FILES})

if(FOCCAR_AUTO_SOURCES)
    target_sources(${PROJECT_NAME}.elf PRIVATE ${FOCCAR_AUTO_SOURCES})
    list(LENGTH FOCCAR_AUTO_SOURCES _foccar_n)
    message(NOTICE "foccar: 自动追加 ${_foccar_n} 个未被 GeneratedSrc.cmake 收录的源文件")
endif()

foreach(_foccar_dir IN LISTS FOCCAR_AUTO_DIRS)
    if(IS_DIRECTORY "${_foccar_dir}")
        target_include_directories(${PROJECT_NAME}.elf PRIVATE "${_foccar_dir}")
    endif()
endforeach()
```

---

## 5. 三个必须提前知道的坑

### 5.1 pyocd 0.45 的日志格式 ≠ cortex-debug 的正则

**症状**：按 F5 后调试直接退出，终端（`gdbserver` 标签页）里看到：

```
SERVER CONSOLE DEBUG: GDBserverConsole: onBackendConnect: gdb-server program client error Error: read ECONNRESET
SERVER CONSOLE DEBUG: onBackendConnect: gdb-server session closed
GDB server session ended. This terminal will be reused, waiting for next session to start...
```

**原因**：cortex-debug 1.12 判断 GDB server 是否就绪，用的是写死的正则：

```js
initMatch(){ return /GDB server started (at|on) port/ }
```

而 pyocd 0.45 打印的是：

```
GDB server listening on port 50000 (core 0) [gdbserver]
```

`started` 变成了 `listening`，正则匹配不上 → cortex-debug 认为 server 没起来 → 超时后杀掉 pyocd 进程 → `ECONNRESET`。

**修复**：launch.json 里每条 pyocd 配置加一行：

```json
"overrideGDBServerStartedRegex": "GDB server listening on port \\d+"
```

### 5.2 ARM GNU Toolchain 15.2 的 gdb 在 Windows 管道下全缓冲

**症状**：按 F5 后弹出：

```
Failed to generate gdb commands: Error: Could not start gdb, no response from gdb
Error: Could not start gdb, no response from gdb
    at Timeout._onTimeout (...cortex-debug-1.12.1\dist\debugadapter.js...)
```

底部调试控制台还能看到：

```
Launching GDB: "C:\Program Files (x86)\Arm\GNU Toolchain mingw-w64-i686-arm-none-eabi\bin\arm-none-eabi-gdb.exe" -q --interpreter=mi2
Error: Unable to start gdb even after 5 seconds or it couldn't even start
```

**原因**：ARM GNU Toolchain 15.2 自带的 gdb 16.3（32 位 mingw 构建）在 Windows 下，**stdout 接管道时是全缓冲的**。cortex-debug 用 `child_process.spawn` 启动它并保持 stdin 打开，gdb 的输出永远不 flush，5 秒后判定「无响应」。

实测对照（Node spawn、stdin 保持打开、写 `-gdb-version`）：

| gdb | 输出 |
|---|---|
| ARM GNU Toolchain 15.2（gdb 16.3） | **空**（缓冲住） |
| Renesas 自带 13.2（gdb 13.2） | 正常返回 `=thread-group-added` / 版本号 |

**修复**：`armToolchainPath` 指向 Renesas 自带的 13.2 工具链：

```json
"armToolchainPath": "C:/Renesas/RA/e2studio_v2026-04.2_fsp_v6.5.0/toolchains/gcc_arm/13.2.rel1/bin"
```

> 验证方法（可选）：用下面这段 Node 脚本测任意 gdb 是否缓冲。
>
> ```js
> const { spawn } = require('child_process');
> const p = spawn('你的gdb路径', ['-q','--interpreter=mi2'], { stdio: ['pipe','pipe','pipe'] });
> let out = '';
> p.stdout.on('data', d => out += d.toString());
> setTimeout(() => p.stdin.write('-gdb-version\n'), 500);
> setTimeout(() => { console.log(JSON.stringify(out.slice(0,200))); p.kill(); }, 2500);
> ```
>
> 输出为空字符串 = 有缓冲问题，必须换 gdb。

### 5.3 clangd 抢走 IntelliSense，F12 失效

**症状**：编译、调试都正常，但右键「转到定义」/ 按 F12 没反应，或者跳转结果不对。

**原因**：装了 `vscode-clangd` 扩展时，它会接管 C/C++ 的 IntelliSense，而本工程 IntelliSense 依赖 `compile_commands.json` 由 cpptools 解析。两个扩展抢同一个能力，clangd 又没配好（`compile_commands.json` 路径不对），结果就是「没有跳转」。

**修复**：
1. 扩展面板搜 `clangd` → 禁用（Disable），或直接卸载
2. 确认 `ms-vscode.cpptools` 是启用状态
3. 重新打开工程，等右下角出现 `C/C++: 解析配置...`，然后 `Ctrl+Shift+P` → `C/C++: 重新扫描工作区`
4. 测试：在 `new_thread0_entry.c` 里把光标放到 `R_IOPORT_PinWrite` 上按 F12，应跳到 `ra/fsp/src/r_ioport/r_ioport.c`

> 如果 clangd 被其他 profile 状态卡住（比如「扩展已禁用但仍占着」），检查
> `%APPDATA%\Code\User\globalStorage\state.vscdb` 里的 `extensionsIdentifiers/disabled` 列表，确保 `llvm-vs-code-extensions.vscode-clangd` 在里面。

---

## 6. 日常操作

### 6.1 编译 + 烧录（不调试）

在 VS Code 里：

1. `Ctrl+Shift+P` → 输入 `run task` → 选 **`Tasks: Run Task`**
2. 选 **`Flash (编译 + 烧录，不调试)`**
3. 看到 `Erased ... bytes` / `Programmed ... bytes` 即成功，板子自动复位运行

命令行等价：

```powershell
cd C:\aWorkspace\foc-car\foccar
cmake --build build/Debug
python -m pyocd flash -t r7fa6m5bf build\Debug\foccar.elf
```

### 6.2 编译 + 调试

1. 按 `F5`（或左侧 Run and Debug 图标 → 顶部下拉选 **`DAP-Link 下载并调试 (pyOCD)`** → 绿色三角）
2. 它会自动 Build → 烧录 → 停在 `main` 第一行
3. 调试操作：`F9` 断点、`F10` 单步、`F11` 步入、`F5` 继续、`Shift+F5` 停止

**判断调试是否真的停住**：
- 左侧「调用堆栈」出现 `main` / 函数名 = 停住了
- 左侧「调用堆栈」为空 = 还在跑
- 编辑器行号左边出现黄色箭头 = 当前暂停行

### 6.3 烧录和调试的关系

| | 烧录 | 调试 |
|---|---|---|
| 做什么 | 写固件，写完就跑 | 写固件 + 挂调试器 + 停在 main |
| 能打断点 | 不能 | 能 |
| 什么时候用 | 只想看效果 | 日常开发 |

**两者不能同时用**：调试会话没停时再烧录会报 `device busy`，先 `Shift+F5` 停止调试。

---

## 7. 函数跳转（F12）正常的条件清单

按顺序检查，缺一不可：

1. **工程构建成功过一次** —— `build/Debug/compile_commands.json` 必须存在
   ```powershell
   Test-Path C:\aWorkspace\foc-car\foccar\build\Debug\compile_commands.json
   # 应为 True
   ```
2. **`c_cpp_properties.json` 的 `compileCommands` 指向它**（4.4 节）
3. **clangd 扩展已禁用**（5.3 节）
4. **C/C++ 扩展已启用**，且右下角状态栏显示 `Win32` 之外还有 C/C++ 的解析状态
5. **`ARM_GCC_TOOLCHAIN_PATH` 环境变量已设置**且 VS Code 已重启（4.4 里的 `compilerPath` 依赖它）

验证方法：打开 `foccar/src/new_thread0_entry.c`，光标放在 `R_IOPORT_PinWrite` 上按 `F12`，应跳到 `foccar/ra/fsp/src/r_ioport/r_ioport.c`。

---

## 8. 故障排查表

| 现象 | 原因 | 处理 |
|---|---|---|
| `pyocd list` 空 | 线是充电线 / 驱动没装 / 板子没上电 | 换数据线；装 `7_相关驱动` 里的 CH343SER；确认 J1 口 |
| `no connected debug probes` | 调试器被占用 | 关掉其它 pyocd/调试会话；拔插 USB |
| `unknown file format 'srec'` | pyocd 0.45 不支持 `.srec` | 用 `foccar.elf` |
| 烧录报 `device busy` | 调试会话没停 | `Shift+F5` 停止调试再烧 |
| 调试报 `read ECONNRESET` | pyocd 日志格式不匹配 | 加 `overrideGDBServerStartedRegex`（5.1） |
| 调试报 `Could not start gdb` | gdb 缓冲 bug | `armToolchainPath` 换 13.2（5.2） |
| F5 后停在别处 / 不启动 | `runToEntryPoint` 或 `preLaunchTask` 配置不对 | 检查 launch.json 的 `executable` 路径 |
| F12 没反应 | compile_commands.json 不存在 / clangd 抢了 | 见第 7 节 |
| 编译报 `ARM_GCC_TOOLCHAIN_PATH` 未定义 | 环境变量没设或没重启 VS Code | 设变量后重启 VS Code |
| RASC 每次构建都重新生成很慢 | 正常现象（`prebuild.cmake` 会跑 RASC） | 无解，等它跑完 |

**查看完整调试日志**：launch.json 里把 `"showDevDebugOutput": "none"` 改成 `"raw"`，重跑 F5，「调试控制台」里会出现完整的 GDB/MI 交互和 pyocd 输出。排查完改回 `"none"`。

---

## 9. 验收清单

全部打勾即配置完成：

- [ ] `pyocd list` 能看到板载 DAP-Link
- [ ] `cmake --build build/Debug` 成功产出 `foccar.elf`
- [ ] `python -m pyocd flash -t r7fa6m5bf build\Debug\foccar.elf` 打印 `Programmed`
- [ ] VS Code 按 `F5` 能停在 `main`
- [ ] 左侧「调用堆栈」显示函数名，「变量」能展开局部变量
- [ ] `F9` 打断点后程序能停在断点行（黄色箭头）
- [ ] `F10` 单步、`F5` 继续正常
- [ ] `Ctrl+Shift+P` → `Tasks: Run Task` → `Flash` 能一键编译+烧录
- [ ] 在 `new_thread0_entry.c` 里 `F12` 能跳到 `R_IOPORT_PinWrite` 的定义
- [ ] LED（P400）按代码里的延时闪烁

---

## 附录 A：本机实测版本汇总

| 组件 | 版本 |
|---|---|
| FSP / e2studio | v2026-04.2 / FSP v6.5.0 |
| ARM GCC | 13.2.rel1（Renesas 自带） |
| 调试用 gdb | 13.2（`.../gcc_arm/13.2.rel1/bin/arm-none-eabi-gdb.exe`） |
| pyocd | 0.45.1 |
| cortex-debug | 1.12.1 |
| 目标芯片 | R7FA6M5BF（Cortex-M33） |
| 调试探针 | wch.cn WCH CMSIS-DAP（CH547F，板载） |

## 附录 B：手动验证 GDB 链路（调试出问题时用）

不通过 VS Code，直接验证 pyocd + gdb 是否正常：

```powershell
# 终端 1：启动 gdbserver
python -m pyocd gdbserver --port 50000 --target r7fa6m5bf `
  --elf C:\aWorkspace\foc-car\foccar\build\Debug\foccar.elf --persist

# 终端 2：用 gdb 连一下（--batch 模式下 stdin 会关闭，所以能正常输出）
& "C:\Renesas\RA\e2studio_v2026-04.2_fsp_v6.5.0\toolchains\gcc_arm\13.2.rel1\bin\arm-none-eabi-gdb.exe" `
  -batch `
  -ex "target extended-remote localhost:50000" `
  -ex "monitor reset halt" `
  -ex "info registers pc" `
  -ex "quit" `
  C:\aWorkspace\foc-car\foccar\build\Debug\foccar.elf
```

**成功判据**：

```
Resetting target with halt
Successfully halted device on reset
pc             0xXXXX   0xXXXX <某个函数+偏移>
```

如果这一步能成功、但 VS Code 里 F5 失败，问题一定在 cortex-debug 的配置（正则 / gdb 路径），不在硬件。
