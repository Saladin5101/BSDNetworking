# BSDNetworking.framework - Extensions to Network.framework
![CI](https://github.com/Saladin5101/BSDNetworking/actions/workflows/main.yml/badge.svg)<br>
I once hoped to write an iPXE server in Swift on macOS to install Fedora on all the computers in my home. (Yes, a rather ironic idea.)
But our `Network.framework` has many problems, they make `Network.framework` is not better than BSD socket.
My idea is: why we don't write a framework for Swift, let Swift can use the socket of BSD?
So, I write this frameork.
## Install 
### Install by SPM
You can install this library by SPM. To do that, you should write your Package.swift like this
```swift
// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TheirProject",
    dependencies: [
        .package(url: "https://github.com/Saladin5101/BSDNetworking.git", from: "1.0.0")
    ],
    targets: [
        .target(
            name: "TheirProject",
            dependencies: [
                .product(name: "BSDNetworking", package: "BSDNetworking")
            ]
        )
    ]
)
```

Then, when you're running `swift build`, SPM will pull this library by it own.
### If you're using Xcode
1. You can click File > Add Package Dependencies...
2. In the Package Dependecies Management screen, click "GitHub".
3. Enter the URL: `https://github.com/Saladin5101/BSDNetworking.git"

### Requirements
- Your device's operating system: macOS version 13 or later
- Your Swift: 6.0 or later

### Your end-user's requirements
- macOS: v10.13 or later

## Contribution
### Start your first contribute
If you want to be a contributor, you can:
0. Fork this repo
1. Clone this repo to your local
2. Apply your fixes
3. Push it to your fork repo
4. Open a Pull Request.
### Issues
If you have any problems, you can submit a feedback [here](https://github.com/Saladin5101/BSDNetworking/issues).
> [!NOTE]
> You need to distinguish between the framework and the software that uses it.
> While I cannot guarantee that this framework will be entirely free of errors, I have no desire to pay the price for someone else’s mistakes.
> So, please report any software bugs to the respective developers; if the issue lies within my framework, feel free to open an issue thread.
## License
This framework licensed under GNU Affero GPL Version 3 or later.
This program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU Affero General Public License for more details.
