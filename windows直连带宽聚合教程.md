# Windows直连带宽聚合教程
## 此方法支持多网口聚合，也支持网口和wifi聚合。用usb外接一个网卡，理论上也可以按我这么聚合。此方法的原理就是利用Windows自带的Powershell的链路聚合功能可实现多网卡的链路聚合，又称为NIC Teaming（网卡绑定），win10 1903以后的版本以及win11都可使用。
## 帖主是西海岸校区的，主要在西海岸进行测试，其余校区请自行测试，理论上应该都能用。

## 注：并不是所有软件都能用起来这个叠加，具体需要大家多尝试，我目前只尝试了迅雷可以，说实话还是用路由器的效果好，用这个Windows的叠加，只能是权益之计
# 这个方法用测速器大概率是测不出来叠加的，但是用一些软件下载的时候会有叠加效果

## 更新了exe登录工具，添加了一个带宽聚合标签页，使用方法如下：
1. 先将网线插入各个网口，用WiFi的话也将校园网wifi连接上，但是都不要登录，弹登录网页也不要去登
以一个wifi和一个网口为例，为大家演示
<img width="2024" height="1211" alt="image" src="https://github.com/user-attachments/assets/abaa7a95-19cf-4973-aec5-fbf5648c7043" />
2. 打开【登录工具】，点击上面的【带宽叠加】标签页，先点击【刷新适配器】，然后输入校园网账号密码，再点击【登录网口】，等待登录完成（中间会卡几秒，等待登录完成即可），这个时候，任务管理器会里你会看到你的网卡：一个网口和 一个wifi，如图所示：
<img width="1091" height="1004" alt="微信图片_20250921150127_664_3" src="https://github.com/user-attachments/assets/8174e4aa-ed7f-4fd9-beef-9fe2f58bd836" />
3. 然后点击【带宽叠加】等运行完成之后，你的任务管理器中就会只剩下一个新建立的叠加网口，名字为Muti_WAN，如图：
<img width="1076" height="1004" alt="微信图片_20250921145906_662_3" src="https://github.com/user-attachments/assets/475814dc-eeed-4d82-a61f-0b89a712fc31" />
4. 此时带宽叠加已经成功，网络里会显示你原本的2个网洛和新叠加的网络，如图：
<img width="1305" height="330" alt="微信图片_20250921145819_661_3" src="https://github.com/user-attachments/assets/0aacf2ea-27bf-4cbd-a0d3-be71db482174" />
5. 这个时候叠加已经成功

## 注意事项：
# 如果想取消叠加，则点击【恢复默认】，等待运行完成即可撤销叠加。若再重新叠加，则从【刷新适配器】开始，全重新操作一遍。
# 若登录出现关于SSL的报错，请勾选【跳过SSL证书验证】
# <font color="red">**注：必须参加叠加的网口都连着，叠加才会有网，如果拔了一个，就会没网**</font>

## 实测效果：
<img width="2155" height="980" alt="微信图片_20250921140426_652_3" src="https://github.com/user-attachments/assets/285371a7-c421-4df5-80d1-a258e4604467" />
<img width="1005" height="230" alt="微信图片_20250921135551_648_3" src="https://github.com/user-attachments/assets/158c0a5e-f164-4fd0-8bd3-393edb5b685f" />



