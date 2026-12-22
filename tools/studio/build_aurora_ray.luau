local HS=game:GetService("HttpService");local IS=game:GetService("InsertService");local RS=game.ReplicatedStorage;local f=RS.CreatureModels
local S=HS:JSONDecode([==[{"parts":[["AuroraGreenL_1","WingL",5.5,6.531,3.438,2.269,3.438,10.312,"52F2A0","N"],["AuroraGreenL_2","WingL",-4.125,9.556,3.438,2.269,9.488,7.562,"52F2A0","N"],["AuroraGreenR_1","WingR",-5.5,6.531,3.438,2.269,3.438,10.312,"52F2A0","N"],["AuroraGreenR_2","WingR",4.125,9.556,3.438,2.269,9.488,7.562,"52F2A0","N"],["AuroraTealL_1","WingL",3.094,7.288,3.438,2.269,4.95,9.625,"3FE0D0","N"],["AuroraTealL_2","WingL",-6.531,10.312,3.438,2.269,11.0,6.875,"3FE0D0","N"],["AuroraTealR_1","WingR",-3.094,7.288,3.438,2.269,4.95,9.625,"3FE0D0","N"],["AuroraTealR_2","WingR",6.531,10.312,3.438,2.269,11.0,6.875,"3FE0D0","N"],["AuroraVioletL_1","WingL",0.688,8.044,3.438,2.269,6.463,8.938,"9B6BFF","N"],["AuroraVioletR_1","WingR",-0.688,8.044,3.438,2.269,6.463,8.938,"9B6BFF","N"],["AuroraPinkL_1","WingL",-1.719,8.8,3.438,2.269,7.975,8.25,"FF6BD6","N"],["AuroraPinkR_1","WingR",1.719,8.8,3.438,2.269,7.975,8.25,"FF6BD6","N"],["WingExtL_1","WingL",-9.969,-0.688,5.5,3.438,2.062,8.25,"3A3D9A","S"],["WingExtL_2","WingL",-12.375,0.344,7.219,3.094,1.788,6.875,"3A3D9A","S"],["WingExtL_3","WingL",-14.438,1.375,8.938,2.406,1.513,5.5,"3A3D9A","S"],["WingExtR_1","WingR",9.969,-0.688,5.5,3.438,2.062,8.25,"3A3D9A","S"],["WingExtR_2","WingR",12.375,0.344,7.219,3.094,1.788,6.875,"3A3D9A","S"],["WingExtR_3","WingR",14.438,1.375,8.938,2.406,1.513,5.5,"3A3D9A","S"],["FlatTail_1","Body",-0.0,-2.406,16.5,3.438,2.062,5.5,"3FE0D0","N"],["FlatTail_2","Body",-0.0,-2.75,20.625,2.475,1.788,4.125,"3FE0D0","N"],["FlatTail_3","Body",-0.0,-3.094,24.062,1.65,1.513,3.438,"3FE0D0","N"],["EyeRidges_1","Body",-4.125,3.781,-13.612,4.125,1.1,0.962,"52F2A0","N"],["EyeRidges_2","Body",4.125,3.781,-13.612,4.125,1.1,0.962,"52F2A0","N"],["StarFlecks_1","Body",15.125,5.844,-2.062,1.513,1.513,1.513,"FFF6C8","N"],["StarFlecks_2","Body",-16.5,7.906,3.438,1.513,1.513,1.513,"FFF6C8","N"],["StarFlecks_3","Body",11.0,9.969,8.938,1.513,1.513,1.513,"FFF6C8","N"],["StarFlecks_4","Body",-12.375,9.281,-4.812,1.513,1.513,1.513,"FFF6C8","N"],["StarFlecks_5","Body",5.5,12.719,-7.562,1.513,1.513,1.513,"FFF6C8","N"],["StarFlecks_6","Body",-6.188,14.094,6.188,1.513,1.513,1.513,"FFF6C8","N"],["PaintDab_1","Body",-1.375,7.562,1.719,4.125,0.688,0.688,"52F2A0","N"],["PaintDab_2","Body",-0.344,7.562,0.344,0.688,0.688,2.062,"52F2A0","N"],["PaintDab_3","Body",-1.031,7.562,-1.031,0.688,0.688,0.688,"52F2A0","N"],["PaintDab_4","Body",-2.062,7.562,0.688,2.75,0.688,1.375,"52F2A0","N"],["PaintDab_5","Body",-1.719,7.562,-0.344,0.688,0.688,0.688,"52F2A0","N"],["PaintDab_6","Body",-2.406,7.562,-1.031,0.688,0.688,0.688,"52F2A0","N"],["PaintDab_7","Body",-3.094,7.562,-0.344,0.688,0.688,0.688,"52F2A0","N"],["PaintDab_8","Body",-3.781,7.562,1.031,0.688,0.688,0.688,"52F2A0","N"]],"atts":[["AuraCore","Body",-0.0,-1.031,2.062],["AuroraBeamL0","WingL",4.812,0.0,7.562],["AuroraBeamL1","WingL",-7.562,-7.562,10.312],["AuroraBeamR0","WingR",-4.812,0.0,7.562],["AuroraBeamR1","WingR",7.562,-7.562,10.312],["WingTrailL0","WingL",-7.562,-0.688,6.875],["WingTrailL1","WingL",-7.562,-3.438,6.875],["WingTrailR0","WingR",7.562,-0.688,6.875],["WingTrailR1","WingR",7.562,-3.438,6.875],["TailSparkle","Tail2",-1.719,19.25,9.625],["AuroraGlow","Body",-0.0,0.344,2.062],["WeatherAnchor","Body",-0.0,-1.031,2.062]]}]==])
local MAT={G=Enum.Material.Glass,S=Enum.Material.SmoothPlastic,N=Enum.Material.Neon,P=Enum.Material.Plastic}
local function img(dec) local ok,am=pcall(IS.LoadAsset,IS,dec) local dc=ok and am:FindFirstChildWhichIsA("Decal",true) local t=dc and dc.Texture if ok then am:Destroy() end return t end
local out={}
-- Whale texture swap
local wt=img(140300580748594)
if wt then local w=f.TempestWhale w:SetAttribute("Tex_Base",wt) for _,d in w:GetDescendants() do if d:IsA("MeshPart") then d.TextureID=wt end end end
table.insert(out,"whale tex "..tostring(wt))
local tex=img(81216910594701) if not tex then return "NO RAY IMAGE" end
local src for _,d in (RS:FindFirstChild("CatchingAnimalsPack") or game.ServerStorage.CatchingAnimalsPack):GetDescendants() do if d:IsA("Model") and d:GetAttribute("AnimalId")=="MantaRay" then src=d break end end
local old=f:FindFirstChild("AuroraRay") if old then old:Destroy() end
local m=src:Clone() m.Name="AuroraRay"
for _,a in {"Tex_Golden","Tex_Crystal","Tex_Fossil","DisplayName"} do m:SetAttribute(a,nil) end
m:SetAttribute("CreatureId","AuroraRay") m:SetAttribute("SourceAnimal","MantaRay") m:SetAttribute("Tex_Base",tex)
m:SetAttribute("FxTier","Secret") m:SetAttribute("AuraColour",Color3.fromHex("B79CFF")) m:SetAttribute("TrailColour",Color3.fromHex("3FE0D0"))
for _,d in m:GetDescendants() do if d:IsA("SurfaceAppearance") then d:Destroy() end end
local k=m:GetScale()/5.5
for _,nm in {"Tail2","Tail1"} do local p=m:FindFirstChild(nm,true) if p then for _,j in m:GetDescendants() do if j:IsA("JointInstance") and (j.Part1==p or j.Part0==p) then j:Destroy() end end p:Destroy() end end
for _,d in m:GetDescendants() do if d:IsA("MeshPart") then d.TextureID=tex end end
local n=0
for _,p in S.parts do local par=m:FindFirstChild(p[2],true) if par then
 local pt=Instance.new("Part") pt.Name=p[1] pt.Size=Vector3.new(p[6],p[7],p[8])*k pt.Color=Color3.fromHex(p[9]) pt.Material=MAT[p[10]] or Enum.Material.SmoothPlastic
 if p[10]=="G" then pt.Transparency=0.35 end
 pt.CanCollide=false pt.CanQuery=false pt.CanTouch=false pt.Massless=true
 pt.TopSurface=Enum.SurfaceType.Smooth pt.BottomSurface=Enum.SurfaceType.Smooth
 pt.CFrame=par.CFrame*CFrame.new(p[3]*k,p[4]*k,p[5]*k)
 local w=Instance.new("Weld") w.Name="FxWeld" w.Part0=par w.Part1=pt w.C0=par.CFrame:Inverse()*pt.CFrame w.Parent=pt pt.Parent=par n+=1 end end
local na=0
for _,a in S.atts do local par=m:FindFirstChild(a[2],true) local pos=Vector3.new(a[3],a[4],a[5])*k
 if not par then par=m:FindFirstChild("FlatTail_3",true) or m:FindFirstChild("Body",true) pos=Vector3.zero end
 local x=Instance.new("Attachment") x.Name=a[1] x.Position=pos x.Parent=par na+=1 end
m.Parent=f
local _,s=m:GetBoundingBox()
table.insert(out,string.format("ray %s k=%.2f addons=%d atts=%d sc=%.2f size=%.1fx%.1fx%.1f",tex,k,n,na,m:GetScale(),s.X,s.Y,s.Z))
return table.concat(out,"\n")
