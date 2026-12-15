import torch
from torch import nn
from torch.nn import functional as F
from torchvision.models import mobilenet_v3_small, MobileNet_V3_Small_Weights


class MobileEncoder(nn.Module):
    channels=[16,16,24,48,576]
    def __init__(self,pretrained=True):
        super().__init__()
        self.features=mobilenet_v3_small(weights=MobileNet_V3_Small_Weights.DEFAULT if pretrained else None).features
        # torchvision MobileNetV3-Small: stride 2/4/8/16/32, checked in API smoke test.
        self.indices={0,1,3,8,12}
    def forward(self,x):
        result=[]
        for i,layer in enumerate(self.features):
            x=layer(x)
            if i in self.indices:result.append(x)
        return result


class LightBlock(nn.Sequential):
    def __init__(self,cin,cout):
        super().__init__(nn.Conv2d(cin,cin,3,padding=1,groups=cin,bias=False),
                         nn.BatchNorm2d(cin),nn.ReLU(inplace=True),nn.Conv2d(cin,cout,1,bias=False),
                         nn.BatchNorm2d(cout),nn.ReLU(inplace=True))


class MobileUNet(nn.Module):
    def __init__(self,classes=3,pretrained=True):
        super().__init__();self.encoder=MobileEncoder(pretrained)
        self.bridge=nn.Conv2d(576,96,1)
        self.blocks=nn.ModuleList([LightBlock(96+48,64),LightBlock(64+24,32),LightBlock(32+16,24),LightBlock(24+16,16)])
        self.head=nn.Conv2d(16,classes,1)
    def forward(self,x):
        size=x.shape[-2:];features=self.encoder(x);out=self.bridge(features[-1])
        for layer,skip in zip(self.blocks,reversed(features[:-1])):
            out=layer(torch.cat([F.interpolate(out,size=skip.shape[-2:],mode='bilinear',align_corners=False),skip],1))
        return F.interpolate(self.head(out),size=size,mode='bilinear',align_corners=False)


class MobileLRASPP(nn.Module):
    """LR-ASPP design with the SAME Small encoder, not mislabeled torchvision Large."""
    def __init__(self,classes=3,pretrained=True):
        super().__init__();self.encoder=MobileEncoder(pretrained)
        self.project=nn.Sequential(nn.Conv2d(576,128,1,bias=False),nn.BatchNorm2d(128),nn.ReLU())
        self.gate=nn.Sequential(nn.AdaptiveAvgPool2d(1),nn.Conv2d(576,128,1),nn.Sigmoid())
        self.low_head=nn.Conv2d(24,classes,1);self.high_head=nn.Conv2d(128,classes,1)
    def forward(self,x):
        features=self.encoder(x);low,high=features[2],features[-1]
        out=self.high_head(self.project(high)*self.gate(high))
        out=F.interpolate(out,size=low.shape[-2:],mode='bilinear',align_corners=False)+self.low_head(low)
        return F.interpolate(out,size=x.shape[-2:],mode='bilinear',align_corners=False)


def build_segmentation(name,classes,pretrained=True):
    if name=='mobile_unet':return MobileUNet(classes,pretrained)
    if name=='mobile_lraspp':return MobileLRASPP(classes,pretrained)
    raise ValueError(f'Unsupported segmentation model: {name}; PP-LiteSeg is an optional external PaddleSeg experiment')


def build_quality(name='mobilenet_v3_small',pretrained=True):
    if name=='mobilenet_v3_small':
        model=mobilenet_v3_small(weights=MobileNet_V3_Small_Weights.DEFAULT if pretrained else None)
        model.classifier[-1]=nn.Linear(model.classifier[-1].in_features,5)
        return model
    if name=='tf_efficientnet_lite0':
        import timm
        if name not in timm.list_models(name,pretrained=pretrained):
            raise ValueError('Installed timm has no compatible EfficientNet-Lite0 weights')
        return timm.create_model(name,pretrained=pretrained,num_classes=5)
    raise ValueError(name)
