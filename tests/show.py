import sys, json
for line in sys.stdin:
    line = line.rstrip("\n").replace("\\134", "\\")
    if line.startswith("{"):
        d = json.loads(line)
        print("==", d.get("file"), "|", d.get("engine"), "|", d.get("seconds"), "s", "| ERROR " + d["error"] if "error" in d else "")
        for k in ["documentType", "sender", "amountDue", "deadline", "urgency", "summary", "nextSteps", "ifIgnored", "reason", "onDeviceError", "redaction", "askGrounded", "askAnswer"]:
            if k in d: print("   ", k, ":", d[k])
    else:
        print(line[:340])
