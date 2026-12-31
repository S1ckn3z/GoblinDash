"""Generate images with FLUX.2 klein 4B in a local ComfyUI. python -I tools/art/gen.py tools/art/prompts.json [name prefix...]"""
import json, sys, time, urllib.request, urllib.error
H="http://127.0.0.1:8191"   # ComfyUI; reference images (refs) are read from its input folder
def graph(j):
    w,h=j.get("w",768),j.get("h",768)
    g={"unet":{"class_type":"UNETLoader","inputs":{"unet_name":"flux-2-klein-4b-fp8.safetensors","weight_dtype":"default"}},
     "clip":{"class_type":"CLIPLoader","inputs":{"clip_name":"qwen_3_4b.safetensors","type":"flux2","device":"default"}},
     "vae":{"class_type":"VAELoader","inputs":{"vae_name":"flux2-vae.safetensors"}},
     "pos":{"class_type":"CLIPTextEncode","inputs":{"clip":["clip",0],"text":j["prompt"]}},
     "neg":{"class_type":"ConditioningZeroOut","inputs":{"conditioning":["pos",0]}},
     "lat":{"class_type":"EmptyFlux2LatentImage","inputs":{"width":w,"height":h,"batch_size":1}},
     "noise":{"class_type":"RandomNoise","inputs":{"noise_seed":j.get("seed",1)}},
     "smp":{"class_type":"KSamplerSelect","inputs":{"sampler_name":"euler"}},
     "sig":{"class_type":"Flux2Scheduler","inputs":{"steps":j.get("steps",4),"width":w,"height":h}}}
    p,n=["pos",0],["neg",0]
    for i,r in enumerate(j.get("refs",[])):
        g[f"i{i}"]={"class_type":"LoadImage","inputs":{"image":r}}
        g[f"s{i}"]={"class_type":"ImageScaleToTotalPixels","inputs":{"image":[f"i{i}",0],"upscale_method":"lanczos","megapixels":j.get("refmp",0.5),"resolution_steps":1}}
        g[f"e{i}"]={"class_type":"VAEEncode","inputs":{"pixels":[f"s{i}",0],"vae":["vae",0]}}
        g[f"p{i}"]={"class_type":"ReferenceLatent","inputs":{"conditioning":p,"latent":[f"e{i}",0]}}
        g[f"n{i}"]={"class_type":"ReferenceLatent","inputs":{"conditioning":n,"latent":[f"e{i}",0]}}
        p,n=[f"p{i}",0],[f"n{i}",0]
    g["gd"]={"class_type":"CFGGuider","inputs":{"model":["unet",0],"positive":p,"negative":n,"cfg":1.0}}
    g["sa"]={"class_type":"SamplerCustomAdvanced","inputs":{"noise":["noise",0],"guider":["gd",0],"sampler":["smp",0],"sigmas":["sig",0],"latent_image":["lat",0]}}
    g["de"]={"class_type":"VAEDecode","inputs":{"samples":["sa",0],"vae":["vae",0]}}
    g["sv"]={"class_type":"SaveImage","inputs":{"images":["de",0],"filename_prefix":j["name"]}}
    return g
def get(u):
    return json.load(urllib.request.urlopen(H+u,timeout=20))
jobs=json.load(open(sys.argv[1],encoding="utf-8")); t0=time.time()
if sys.argv[2:]: jobs=[j for j in jobs if j["name"].startswith(tuple(sys.argv[2:]))]
while True:
    try: get("/system_stats"); break
    except OSError:
        if time.time()-t0>150: sys.exit("ComfyUI does not start")
        time.sleep(2)
ids=[]
for j in jobs:
    try:
        r=urllib.request.urlopen(urllib.request.Request(H+"/prompt",json.dumps({"prompt":graph(j)}).encode(),{"Content-Type":"application/json"}))
        ids.append((j["name"],json.load(r)["prompt_id"]))
    except urllib.error.HTTPError as e: print("REFUSED",j["name"],e.read().decode()[:1500])
last=time.time()
for n,i in ids:
    while True:
        h=get("/history/"+i)
        if i in h: break
        if time.time()-t0>540: sys.exit("Timed out at "+n)
        time.sleep(1)
    st=h[i]["status"]["status_str"]; f=[x["filename"] for o in h[i]["outputs"].values() for x in o.get("images",[])]
    print(st,n,f,f"{time.time()-last:.0f}s",flush=True); last=time.time()
    if st!="success": print(json.dumps(h[i]["status"])[:1500])
