"""Portable full-image inference matching available_labels_001 preprocessing."""
from pathlib import Path
import argparse
import csv
import json
import numpy as np
from PIL import Image
import torch
from architectures import MobileUNet
from geometry import letterbox, restore_logits, partition_six, white_overlay

ROOT = Path(__file__).resolve().parent
MEAN = np.array([.485, .456, .406], np.float32)
STD = np.array([.229, .224, .225], np.float32)


def load_segmenter(device='cpu'):
    state = torch.load(ROOT/'weights/mobile_unet.pth', map_location='cpu', weights_only=True)
    if state['classes'] != 3 or state['class_names'][-1] != 'Color Difference Candidate':
        raise ValueError('Unexpected checkpoint classes')
    model = MobileUNet(classes=3, pretrained=False)
    model.load_state_dict(state['state_dict'], strict=True)
    return model.to(device).float().eval(), int(state['image_size'])


def predict_labels(rgb, model, size=320, device='cpu'):
    canvas, _, geometry = letterbox(rgb, size=size)
    normalized = (canvas.astype(np.float32)/255. - MEAN)/STD
    x = torch.from_numpy(normalized.transpose(2, 0, 1).copy())[None].to(device)
    with torch.inference_mode():
        logits = model(x)[0].float().cpu().numpy()
    return restore_logits(logits, geometry).argmax(0).astype(np.uint8)


def compute_coverage(labels, base=None, tip=None, ignore=None):
    """Only call A-F defined when caller supplies a direction; never infer it by PCA."""
    tongue = labels > 0
    candidate = labels == 2
    valid = np.ones_like(tongue) if ignore is None else ~np.asarray(ignore, dtype=bool)
    if valid.shape != tongue.shape:
        raise ValueError('Ignore mask must match the decoded image dimensions')
    if (base is None) != (tip is None):
        raise ValueError('Supply both base and tip, or neither')
    regions = None
    reason = 'missing_base_tip'
    if base is not None:
        points = np.asarray([base, tip], float)
        if points.shape != (2, 2) or not np.isfinite(points).all():
            raise ValueError('base and tip must be two finite x,y pairs')
        h, w = labels.shape
        if np.any(points < 0) or np.any(points[:, 0] >= w) or np.any(points[:, 1] >= h):
            raise ValueError('base/tip coordinates must be inside the decoded image')
        try:
            regions = partition_six(tongue, base, tip)
        except ValueError as exc:
            reason = str(exc)
    rows = []
    for i, name in enumerate(list('ABCDEF')+['Total'], 1):
        roi = (tongue if name == 'Total' else regions == i if regions is not None else np.zeros_like(tongue)) & valid
        count = int(roi.sum()); positive = int((candidate & roi).sum())
        evaluated = count > 0 and (name == 'Total' or regions is not None)
        rows.append(dict(region=name, tongue_pixels=count if evaluated else None,
                         candidate_pixels=positive if evaluated else None,
                         candidate_coverage_percent=100.*positive/count if evaluated else None,
                         status='evaluated' if evaluated else 'not_evaluated',
                         reason='' if evaluated else reason if name != 'Total' else 'empty_valid_tongue'))
    if regions is not None and all(r['status']=='evaluated' for r in rows):
        for key in ['tongue_pixels','candidate_pixels']:
            assert sum(r[key] for r in rows[:6]) == rows[-1][key]
    return rows, regions


def detect(rgb, device, confidence=.25):
    from ultralytics import YOLO
    detector = YOLO(str(ROOT/'weights/yolo11n.pt'))
    names = list(detector.names.values()) if isinstance(detector.names,dict) else detector.names
    if names != ['tongue']:
        raise ValueError('Detector must have the single trained tongue class')
    result = detector.predict(rgb[..., ::-1].copy(), imgsz=320, conf=confidence,
                              device=device, verbose=False)[0]
    return [dict(xyxy=box.xyxy[0].cpu().tolist(), confidence=float(box.conf[0]), class_id=int(box.cls[0]))
            for box in result.boxes] if result.boxes is not None else []


def assess_auto_iqa(rgb, device='cpu'):
    path=ROOT/'weights/mobilenet_iqa_auto.pth'
    if not path.exists():return dict(status='not_evaluated',reason='No IQA checkpoint in this bundle')
    from torchvision.models import mobilenet_v3_small
    state=torch.load(path,map_location='cpu',weights_only=True)
    classes=state['classes'];model=mobilenet_v3_small(weights=None)
    model.classifier[-1]=torch.nn.Linear(model.classifier[-1].in_features,len(classes))
    model.load_state_dict(state['state_dict'],strict=True);model=model.to(device).float().eval()
    canvas,_,_=letterbox(rgb,size=state['image_size'])
    a=(canvas.astype(np.float32)/255.-MEAN)/STD
    with torch.inference_mode():
        prob=model(torch.from_numpy(a.transpose(2,0,1).copy())[None].to(device)).sigmoid()[0].cpu().numpy()
    flags=prob>=np.asarray(state['thresholds']);accept=bool(flags[-1] and not flags[:-1].any())
    return dict(status='auto_rule_pass' if accept else 'auto_reject',human_confirmed=False,
                reference=state['label_reference'],anatomical_posture='not_evaluated',
                probabilities={k:float(v) for k,v in zip(classes,prob)},flags={k:bool(v) for k,v in zip(classes,flags)})


def main():
    parser=argparse.ArgumentParser(description='YOLO + full-image U-Net + optional weak-label IQA + candidate coverage. WTCI is not evaluated.')
    parser.add_argument('--image', type=Path, required=True)
    parser.add_argument('--output', type=Path, default=Path('output'))
    parser.add_argument('--device', choices=['cpu','cuda','auto'], default='cpu')
    parser.add_argument('--base', type=float, nargs=2, metavar=('X','Y'))
    parser.add_argument('--tip', type=float, nargs=2, metavar=('X','Y'))
    parser.add_argument('--landmarks-confirmed', action='store_true')
    parser.add_argument('--ignore-mask', type=Path, help='Optional binary reference uncertain mask; same decoded size')
    parser.add_argument('--confidence', type=float, default=.25)
    parser.add_argument('--skip-detection', action='store_true')
    parser.add_argument('--skip-iqa', action='store_true', help='Skip optional automatically trained IQA')
    args=parser.parse_args()
    if not 0 <= args.confidence <= 1:parser.error('confidence must lie in [0,1]')
    if (args.base is None) != (args.tip is None):parser.error('Supply --base and --tip together')
    if args.landmarks_confirmed and args.base is None:parser.error('Confirmation requires --base and --tip')
    if args.device=='cuda' and not torch.cuda.is_available():parser.error('CUDA is unavailable; use --device cpu')
    device='cuda' if args.device=='auto' and torch.cuda.is_available() else 'cpu' if args.device=='auto' else args.device
    torch.set_num_threads(2)
    torch.backends.cudnn.deterministic=True;torch.backends.cudnn.benchmark=False
    # Match notebook pixel coordinates: decode RGB directly; no implicit EXIF rotation.
    with Image.open(args.image) as image:rgb=np.asarray(image.convert('RGB')).copy()
    model,size=load_segmenter(device)
    labels=predict_labels(rgb,model,size,device)
    ignore=None
    if args.ignore_mask:
        with Image.open(args.ignore_mask) as image:ignore=np.asarray(image)>0
        if ignore.ndim!=2:parser.error('Ignore mask must be single-channel')
    rows,regions=compute_coverage(labels,args.base,args.tip,ignore)
    boxes=None if args.skip_detection else detect(rgb,device,args.confidence)
    iqa=dict(status='skipped') if args.skip_iqa else assess_auto_iqa(rgb,device)
    args.output.mkdir(parents=True,exist_ok=True)
    Image.fromarray(labels).save(args.output/'labels.png')
    Image.fromarray((255*(labels>0)).astype(np.uint8)).save(args.output/'tongue_mask.png')
    Image.fromarray((255*(labels==2)).astype(np.uint8)).save(args.output/'candidate_mask.png')
    if regions is not None:Image.fromarray(regions).save(args.output/'regions_A_F.png')
    valid=np.ones(labels.shape,bool) if ignore is None else ~ignore
    overlay=white_overlay(rgb,labels>0,(labels==2)&valid,regions)
    Image.fromarray(overlay).save(args.output/'overlay.png')
    result=dict(run='available_labels_001',label_type='color_difference_proxy_not_confirmed_coating',
                device=device,image_size_wh=[rgb.shape[1],rgb.shape[0]],class_names=['Background','Tongue Body','Color Difference Candidate'],
                segmentation_scope='full_image_independent_of_yolo_boxes_matching_notebook_evaluation',
                detection=boxes,detection_status='skipped' if boxes is None else 'detected' if boxes else 'no_detection',
                coverage=rows,base=args.base,tip=args.tip,direction_confirmed=args.landmarks_confirmed,
                reference_ignore_mask_applied=ignore is not None,ignored_pixels=int(ignore.sum()) if ignore is not None else 0,
                iqa=iqa,iqa_status=iqa['status'],iqa_gates_segmentation=False,
                wtci_status='not_evaluated',clinical_accuracy_evaluated=False)
    (args.output/'result.json').write_text(json.dumps(result,ensure_ascii=False,indent=2),encoding='utf8')
    with (args.output/'coverage.csv').open('w',newline='',encoding='utf-8-sig') as f:
        writer=csv.DictWriter(f,fieldnames=list(rows[0]));writer.writeheader();writer.writerows(rows)
    print(json.dumps(dict(output=str(args.output.resolve()),detection_status=result['detection_status'],coverage=rows),ensure_ascii=False,indent=2))


if __name__=='__main__':main()
