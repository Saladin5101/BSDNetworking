# BSDNetworking - Berkeley Sockets for Swift

![AGPLv3](https://www.gnu.org/graphics/agplv3-155x51.png)
![CI](https://github.com/Saladin5101/BSDNetworking/actions/workflows/main.yml/badge.svg)

Created by [Saladin5101](https://github.com/Saladin5101)

:-)

I once hoped to write an iPXE server, in Swift, on macOS, to install Fedora on all the computers in my home.
(Yes, a rather ironic idea.)

But, I believed that the high-level Networking.framework was streamlined in ways I did not need.

My idea: why not write a Swift framework that is more like the sockets of BSD?

So, I write this framework.

### Issues
> This software is intended for advanced users and is not meant to be perfect, nor does it prioritize the prevention of programmer error.
> If you have any problems, please do submit feedback for that [here](https://github.com/Saladin5101/BSDNetworking/issues).

> [!NOTE]
> When reporting, please distinguish between this framework and the software that uses it.
> While I cannot guarantee that this program will be entirely free of errors, I have no desire to pay the price for someone else’s mistakes.
> So, please report any software bugs to the respective developers; if the issue lies within my framework, feel free to open an issue thread.

## Installation
### Swift Package Manager (SPM)
You can install this library by SPM. To do that, you should write your Package.swift like this:
```swift
// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "YourProject",
    dependencies: [
        .package(url: "https://github.com/Saladin5101/BSDNetworking.git", from: "1.0.1")
    ],
    targets: [
        .target(
            name: "YourProject",
            dependencies: [
                .product(name: "BSDNetworking", package: "BSDNetworking")
            ]
        )
    ]
)
```

Then, when you run `swift build`, SPM will pull a copy of this library for you.

### If you are using Xcode:
1. You can click File > Add Package Dependencies...
2. In the Package Dependecies Management screen, click "GitHub"
3. Enter the URL: `https://github.com/Saladin5101/BSDNetworking.git"

### Requirements
- Your device's operating system: macOS version 13 or later
- Your Swift: 6.0 or later

### Your end-user's requirements
- macOS: v10.13 or later

## Contributing
### Start your first contribution
If you want to be a contributor, you can:

0. Fork this repo ;-)
1. Clone this repo to your computer, or edit on github.com
2. Apply your fixes on a branch ([see GitHub flow](https://docs.github.com/en/get-started/using-github/github-flow#following-github-flow))
3. Push it to your fork repo
4. Open a pull request

Alternatively, you can open an issue to discuss before changing.

## License
This package licensed under GNU Affero GPL Version 3 or later.

This program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.
 
See the GNU Affero General Public License for more details.
