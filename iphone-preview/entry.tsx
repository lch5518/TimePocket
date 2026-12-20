import { AppRegistry } from "react-native-web";
import App from "../mobile/App";
AppRegistry.registerComponent("TimePocket", () => App);
AppRegistry.runApplication("TimePocket", {
  rootTag: document.getElementById("app"),
});
