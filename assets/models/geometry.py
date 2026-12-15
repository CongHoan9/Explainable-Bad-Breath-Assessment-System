import cv2
import numpy as np


def clean_tongue(mask):
    mask=np.asarray(mask,dtype=np.uint8)
    n,labels,stats,_=cv2.connectedComponentsWithStats(mask,8)
    if n<2:raise ValueError('Empty tongue')
    main=(labels==1+np.argmax(stats[1:,cv2.CC_STAT_AREA])).astype(np.uint8)
    contours,_=cv2.findContours(main,cv2.RETR_EXTERNAL,cv2.CHAIN_APPROX_SIMPLE)
    filled=np.zeros_like(main);cv2.drawContours(filled,contours,-1,1,-1)
    return filled.astype(bool)


def pca_axis(mask):
    y,x=np.nonzero(mask)
    if len(x)<6:raise ValueError('Too few pixels')
    points=np.column_stack((x,y));center=points.mean(0)
    _,_,v=np.linalg.svd(points-center,full_matrices=False)
    t=(points-center)@v[0]
    return [list(center+v[0]*t.min()),list(center+v[0]*t.max())]


def partition_six(tongue,base,tip):
    """PCA cannot infer anatomical direction. Require caller-supplied base/tip."""
    y,x=np.nonzero(tongue);b=np.asarray(base,dtype=float);axis=np.asarray(tip,dtype=float)-b
    length=np.linalg.norm(axis)
    if len(x)<6 or length<2:raise ValueError('Empty tongue / invalid landmarks')
    axis/=length;side=np.array([axis[1],-axis[0]])
    points=np.column_stack((x,y))-b;t=points@axis;s=points@side
    bins=np.floor(t-t.min()).astype(int)
    lo=np.full(bins.max()+1,np.inf);hi=np.full_like(lo,-np.inf)
    np.minimum.at(lo,bins,s);np.maximum.at(hi,bins,s)
    f=(s-lo[bins])/np.maximum(hi[bins]-lo[bins],1)
    labels=1+(f>=1/3).astype(int)+(f>=2/3).astype(int)+3*(t>=(t.min()+t.max())/2)
    out=np.zeros(tongue.shape,np.uint8);out[y,x]=labels
    if any(not np.any(out==i) for i in range(1,7)):raise ValueError('One or more empty A-F regions')
    assert np.array_equal(out>0,np.asarray(tongue,dtype=bool))
    return out


def coverage(tongue,coating,regions=None):
    tongue=np.asarray(tongue,dtype=bool);coating=np.asarray(coating,dtype=bool)
    if tongue.shape!=coating.shape or np.any(coating&~tongue):raise ValueError('Coating must be inside tongue')
    if not tongue.any():raise ValueError('Undefined coverage: empty tongue')
    result={}
    masks=[('Total',tongue)]
    if regions is not None:
        if not np.array_equal(regions>0,tongue):raise ValueError('Invalid region union')
        masks=[(chr(64+i),regions==i) for i in range(1,7)]+masks
    for name,mask in masks:
        total=int(mask.sum());positive=int((mask&coating).sum())
        if not total:raise ValueError(f'Undefined coverage: empty region {name}')
        result[name]=dict(tongue_pixels=total,coating_pixels=positive,coverage_percent=100.*positive/total)
    if regions is not None:
        assert sum(result[k]['tongue_pixels'] for k in 'ABCDEF')==result['Total']['tongue_pixels']
        assert sum(result[k]['coating_pixels'] for k in 'ABCDEF')==result['Total']['coating_pixels']
    return result


def white_overlay(rgb,tongue,coating,regions=None):
    out=rgb.copy();mask=np.asarray(tongue,np.uint8);paint=np.zeros(mask.shape,np.uint8)
    width=max(1,round(min(mask.shape)/450))
    contours,_=cv2.findContours(mask,cv2.RETR_EXTERNAL,cv2.CHAIN_APPROX_SIMPLE)
    cv2.drawContours(paint,contours,-1,1,width,cv2.LINE_8)
    if regions is not None:
        edge=np.zeros_like(mask)
        a=(regions[:,:-1]!=regions[:,1:])&(regions[:,:-1]>0)&(regions[:,1:]>0)
        b=(regions[:-1]!=regions[1:])&(regions[:-1]>0)&(regions[1:]>0)
        edge[:,:-1]|=a;edge[:-1]|=b
        paint|=cv2.dilate(edge,np.ones((width,width),np.uint8))
        for i in range(1,7):
            _,_,_,point=cv2.minMaxLoc(cv2.distanceTransform((regions==i).astype(np.uint8),cv2.DIST_L2,5))
            cv2.putText(paint,chr(64+i),point,cv2.FONT_HERSHEY_SIMPLEX,max(.5,min(mask.shape)/1100),1,width,cv2.LINE_8)
    step=max(5,round(min(mask.shape)/140));dots=np.zeros_like(mask);dots[step//2::step,step//2::step]=1
    dots&=np.asarray(coating,np.uint8)
    paint|=cv2.dilate(dots,np.ones((3,3),np.uint8))&mask
    out[paint>0]=255
    return out


def letterbox(rgb,labels=None,size=320):
    h,w=rgb.shape[:2];scale=min(size/w,size/h);nw=max(1,round(w*scale));nh=max(1,round(h*scale))
    ox=(size-nw)//2;oy=(size-nh)//2
    image=np.zeros((size,size,3),np.uint8)
    image[oy:oy+nh,ox:ox+nw]=cv2.resize(rgb,(nw,nh),interpolation=cv2.INTER_AREA)
    label=None
    if labels is not None:
        label=np.full((size,size),255,np.uint8)  # padding ignored in CE / Dice
        label[oy:oy+nh,ox:ox+nw]=cv2.resize(labels,(nw,nh),interpolation=cv2.INTER_NEAREST)
    return image,label,dict(ox=ox,oy=oy,nw=nw,nh=nh,height=h,width=w)


def restore_logits(logits,geometry):
    g=geometry;crop=logits[:,g['oy']:g['oy']+g['nh'],g['ox']:g['ox']+g['nw']]
    return np.stack([cv2.resize(c,(g['width'],g['height']),interpolation=cv2.INTER_LINEAR) for c in crop])


def bbox_from_mask(mask,padding=0.):
    y,x=np.nonzero(mask)
    if not len(x):raise ValueError('Empty mask')
    pad=round(max(x.max()-x.min()+1,y.max()-y.min()+1)*padding)
    return [max(0,int(x.min())-pad),max(0,int(y.min())-pad),
            min(mask.shape[1],int(x.max())+1+pad),min(mask.shape[0],int(y.max())+1+pad)]


def crop_roi(rgb,box,padding=.08):
    h,w=rgb.shape[:2];x0,y0,x1,y1=map(float,box);pad=max(x1-x0,y1-y0)*padding
    bounds=[max(0,int(np.floor(x0-pad))),max(0,int(np.floor(y0-pad))),
            min(w,int(np.ceil(x1+pad))),min(h,int(np.ceil(y1+pad)))]
    a,b,c,d=bounds
    if c<=a or d<=b:raise ValueError('Invalid detection ROI')
    return rgb[b:d,a:c],bounds
