"""Builds demo/MedDecode-demo.mp4 from raw.mp4, markers.txt, caption cards and voiceover."""
import subprocess, sys, os
os.chdir(os.path.dirname(os.path.abspath(__file__)))
t0 = float(open("rec_start.txt").read()) - 2.0   # recording begins 2 s before rec_start (see record.sh)
marks = {}
grounded = True
for line in open("markers.txt"):
    p = line.split()
    if p and p[0] == "DEMO":
        marks.setdefault(p[1], float(p[2]) - t0)
    if "Grounded answer unavailable" in line:
        grounded = False
need = ["start","bill_fill","bill_decode","bill_result","deny_fill","deny_result","draft","lookup","lookup_done","records","rec_result","end"]
missing = [k for k in need if k not in marks]
if missing: sys.exit(f"missing markers: {missing}")
off = max(0.0, marks["start"] - 0.3)   # skip the blank app-launch frames
marks = {k: v - off for k, v in marks.items()}
end = marks["end"] + 0.5
vo = [("s1", marks["start"] + 0.6), ("s2", marks["bill_decode"] + 0.2), ("s3", marks["bill_result"] + 0.4),
      ("s4", marks["deny_result"] + 0.3), ("s5", marks["draft"] + 0.2), ("s6", marks["lookup"]),
      ("s7", marks["rec_result"] + 0.3)]
cards = [("m-intro", 0, marks["bill_fill"]), ("m-bill", marks["bill_fill"], marks["deny_fill"]),
         ("m-deny", marks["deny_fill"], marks["lookup"]), ("m-cloud", marks["lookup"], marks["records"]),
         ("m-records", marks["records"], end)]
args = ["ffmpeg", "-y", "-loglevel", "error", "-loop", "1", "-t", f"{end}", "-i", "cards/bg.png", "-ss", f"{off}", "-t", f"{end}", "-i", "raw.mp4"]
for c, _, _ in cards: args += ["-loop", "1", "-t", f"{end}", "-i", f"cards/{c}.png"]
for v, _ in vo: args += ["-i", f"vo/{v}.m4a"]
f = ["[1:v]fps=30,scale=460:1000,setsar=1[ph]", "[0:v][ph]overlay=1280:40[b0]"]
prev = "b0"
for i, (c, a, b) in enumerate(cards):
    f.append(f"[{prev}][{2+i}:v]overlay=120:230:enable='between(t,{a:.2f},{b:.2f})'[b{i+1}]"); prev = f"b{i+1}"
f.append(f"[{prev}]format=yuv420p[v]")
ai = 2 + len(cards)
for j, (v, at) in enumerate(vo):
    ms = int(at * 1000); f.append(f"[{ai+j}:a]adelay={ms}|{ms}[a{j}]")
f.append("".join(f"[a{j}]" for j in range(len(vo))) + f"amix=inputs={len(vo)}:normalize=0,apad,atrim=0:{end}[a]")
args += ["-filter_complex", ";".join(f), "-map", "[v]", "-map", "[a]", "-c:v", "libx264", "-preset", "veryfast", "-crf", "20",
         "-c:a", "aac", "-b:a", "160k", "-r", "30", "-t", f"{end}", "main.mp4"]
subprocess.run(args, check=True)
subprocess.run(["ffmpeg","-y","-loglevel","error","-loop","1","-t","12","-i","cards/outro.png","-i","vo/s9.m4a",
                "-filter_complex","[0:v]fps=30,format=yuv420p[v];[1:a]apad,atrim=0:12[a]","-map","[v]","-map","[a]",
                "-c:v","libx264","-preset","veryfast","-crf","20","-c:a","aac","-b:a","160k","-r","30","outro.mp4"], check=True)
open("concat.txt","w").write("file 'main.mp4'\nfile 'outro.mp4'\n")
subprocess.run(["ffmpeg","-y","-loglevel","error","-f","concat","-safe","0","-i","concat.txt","-c","copy","MedDecode-demo.mp4"], check=True)
dur = subprocess.run(["ffprobe","-v","error","-show_entries","format=duration","-of","csv=p=0","MedDecode-demo.mp4"],capture_output=True,text=True).stdout.strip()
print(f"grounded={grounded} main={end:.1f}s total={dur}s")
