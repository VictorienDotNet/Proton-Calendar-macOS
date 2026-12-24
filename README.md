# Proton Calendar macOS

A dedicated macOS app for [Proton Calendar](1), so you no longer share its window with Proton Mail. 

[Download the App](https://proton-calendar-app.framer.website)


## Behavior

It’s a simple Webview that opens calendar.proton.me. It stays signed in and doesn't cache any app assets. It doesn't accept other URLs than proton.me and will open in an external browser any external website, like a Zoom meeting for example. The app icon updates daily with the day number.

### Open `.ics` files

Right-click an `.ics` file and choose Open With > Proton Calendar, or drop it on the Dock icon. 

## Developement 

This app was made with Cursor Agent. I review it, but be aware that I am not a macOS developer, rather a web developer. So the code might not be the most optimised and appropriate. In order to build the app, you need Xcode. Once you have it, you can prepare the build and create the package with the following command:

```
swift build -c release && ./package.sh
```

## License

This project is licensed under the [MIT License](LICENSE).

