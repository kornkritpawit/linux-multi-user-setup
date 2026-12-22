# ตั้งค่า DeepSeek Harness ใน Orca

คู่มือนี้ใช้กับแชต DeepSeek Harness ใน Orca ซึ่งเรียก `dsh --profile acp` ตัวอย่างใช้โมเดล `deepseek-v4-flash` ผ่าน LLM gateway ที่รองรับ Anthropic Messages โดยให้แชตใหม่เริ่มที่ Effort **Max** และเลือก **Low / High / Xhigh / Max** ได้

## 1. ติดตั้ง `dsh` บน VM ที่รันแชต

คู่มือนี้ทดสอบกับ `@deepseek-ai/dsh` เวอร์ชัน `0.3.0-rc.1` ซึ่งต้องใช้ Node.js `^24.22.3 || >=26.13.1` ตัวอย่างสำหรับ VM ที่ใช้ `nvm`

```bash
nvm install 24.22.3
nvm use 24.22.3
node --version
npm install -g @deepseek-ai/dsh@0.3.0-rc.1
dsh --version
```

ถ้า `dsh --version` ใช้ได้ใน shell แต่ Orca หาโมเดลไม่เจอ ให้สร้างตัวเรียกใน `~/.local/bin` จาก shell ที่เลือก Node เวอร์ชันที่รองรับไว้แล้ว ตัวเรียกจะจำ path ของ Node และไฟล์เริ่มต้นของ `dsh` บน VM นั้น

```bash
dsh_node="$(command -v node)"
dsh_entry="$(npm root -g)/@deepseek-ai/dsh/lib/bin.js"
dsh_launcher="$HOME/.local/bin/dsh"
mkdir -p "$(dirname "$dsh_launcher")"
if [ -x "$dsh_node" ] && [ -f "$dsh_entry" ]; then
  (
    set -o noclobber
    printf '#!/bin/bash\nexec %q %q "$@"\n' "$dsh_node" "$dsh_entry" > "$dsh_launcher"
  ) && chmod 755 "$dsh_launcher"
fi
"$dsh_launcher" --version
```

รันตัวอย่างนี้ด้วย Bash ถ้ามี `~/.local/bin/dsh` อยู่แล้ว ให้ตรวจ path ที่ตัวเรียกเดิมใช้อยู่ โดยเฉพาะหลังย้ายเวอร์ชัน Node หรือติดตั้ง `dsh` ใหม่

## 2. ตั้งค่าโมเดลในโปรไฟล์ ACP

ตำแหน่งปกติคือ `~/.dsh/profiles/acp/cordis.patch.yml` ถ้าโปรเซส Orca ใช้ `DSH_HOME` ให้ใช้ `$DSH_HOME/profiles/acp/cordis.patch.yml` สร้างโฟลเดอร์ก่อนเปิดไฟล์

```bash
umask 077
mkdir -p "${DSH_HOME:-$HOME/.dsh}/profiles/acp"
```

สำหรับโปรไฟล์ใหม่ ใช้ YAML ด้านล่างได้เลย ให้แทน `baseURL` ด้วย URL ของ gateway ถ้ามี config อยู่แล้ว ให้เพิ่ม `providers.my-gateway` ในรายการ `llm-pi-ai` และแก้ค่าในรายการ `agent-default-model` กับ `acp` ที่มีอยู่

```yaml
- id: llm-pi-ai
  config:
    providers:
      my-gateway:
        displayName: My Gateway
        api: anthropic-messages
        baseURL: https://llm-gateway.example.com
        apiKeyEnv: LLM_GATEWAY_API_KEY
        reasoning: max
        streamIdleTimeoutMs: 3000000
        models:
          - id: deepseek-v4-flash
            contextWindow: 350000      # ใส่ตามเพดานของ gateway
            maxTokens: 128000
            reasoningEfforts:
              low: low
              high: high
              xhigh: xhigh
              max: max
            compat:
              forceAdaptiveThinking: true
- id: agent-default-model
  config:
    provider: my-gateway
    model: deepseek-v4-flash
    reasoningEffort: max
- id: acp
  config:
    provider: my-gateway
    model: deepseek-v4-flash
```

ตัวเลขสองค่านี้ต้องตรงกับที่ gateway รับจริง ไม่ใช่ค่าสูงสุดของโมเดล

- `maxTokens` คือ output สูงสุดที่ขอต่อการเรียกหนึ่งครั้ง
- `contextWindow` ใช้คำนวณว่าเมื่อไรจะย่อบทสนทนา ค่าเริ่มต้นจะย่อที่ค่าน้อยกว่าระหว่าง 80% ของ `contextWindow` กับ `contextWindow − maxTokens − 65,536` ถ้าใส่ 1,000,000 แต่ gateway รับ input แค่ 350,000 แชตจะโดน gateway ปฏิเสธก่อนถึงจุดย่อ

ถ้าไม่แน่ใจ ให้ใส่ `contextWindow` เท่ากับเพดาน input ของ gateway

### รับรูปภาพ

ถ้าโมเดลและ gateway รับรูปได้ ให้เพิ่ม `input` ในรายการโมเดลเดิม แล้วเปิดแชตใหม่เพื่อให้ ACP โหลดค่า

```yaml
          - id: deepseek-v4-flash
            input: [text, image]
```

## 3. ตั้ง credential

เปิด `~/.dsh/.credentials.yaml` หรือ `$DSH_HOME/.credentials.yaml` แล้วเพิ่ม `LLM_GATEWAY_API_KEY` ใต้ `refs` ตัวอย่างสำหรับไฟล์ใหม่

```yaml
version: 1
refs:
  LLM_GATEWAY_API_KEY: 'REPLACE_WITH_TOKEN'
```

ผู้ใช้แต่ละคนควรมี token ของตัวเอง เก็บไฟล์นี้ใน home และให้เจ้าของอ่านได้คนเดียว ห้ามใส่ token จริงใน git

```bash
chmod 600 "${DSH_HOME:-$HOME/.dsh}/.credentials.yaml"
```

## 4. ตรวจสอบใน Orca

```bash
orca agent models --agent dsh --json
```

รายการโมเดลควรมี `deepseek-v4-flash` ใน provider `my-gateway` พร้อม effort ทั้งสี่ระดับ จากนั้นเปิดแชต DeepSeek Harness ใหม่ใน Orca ตรวจว่าเริ่มด้วย **Max** แล้วลองส่งข้อความสั้น ๆ หนึ่งครั้ง

ถ้า `dsh --version` ไม่มี output ให้เช็ก `node --version` ใน shell ที่ Orca ใช้ ถ้า `dsh` รันได้แต่ gateway ตอบ `401` ให้ตรวจว่า token ใน `refs.LLM_GATEWAY_API_KEY` ใช้กับ `baseURL` นั้นได้
