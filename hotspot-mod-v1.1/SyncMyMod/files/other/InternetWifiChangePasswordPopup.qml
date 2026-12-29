import QtQuick 2.0
import HmiGui 1.0
import HmiSettings 1.0
import HmiGuiFramework 1.0
import HmiGuiFramework.Controls 1.0
import Hmi.Ford.Popups 1.0
import Hmi.Ford.Controls 1.0
import Hmi.Ford.Views 1.0
import AL2HMIBridge 1.0

Popup {
    id: root
    isFullScreen: true
    definedSize: Qt.size(AppSettings.screenWidth, AppSettings.screenHeight)
    popupSize: -1

    property string ssidPassword: ""

    Item {
        anchors.fill: parent
		
		HmiImage {
			id: background
		
			anchors.top: parent.top
			anchors.left: parent.left
			source: UiTheme.palette.image("statusBarHomeButton_pressed")
			opacity: touchArea.pressed ? 1 : 0 /* Dirty trick to make toucharea working fine when bg is not visible */
			
			MouseArea {
				id: touchArea
				anchors.fill: parent
				onClicked: ViewController.dismissPopup(root.instanceId)
			}
		}

		HmiImage {
			id: backIcon
			anchors.centerIn: background
		
			source: touchArea.pressed ? UiTheme.palette.icon("40x40/statusbar/icon_back_selected") : UiTheme.palette.icon("40x40/statusbar/icon_back_selectedpressed")
		}

		HmiImage {
			id: backButtonSeparator
			anchors.left: background.right
			source: UiTheme.palette.image("linedivider_2x117")
			height: background.height
		}
		
		HmiImage {
			id: backButtonSeparator2
			anchors.top: background.bottom
			anchors.left: background.left
			width: 800
			source: UiTheme.palette.image("linedivider_772x2")
		}

        TextInputLine {
            id: passwordInput
            anchors.top: parent.top
            anchors.left: backButtonSeparator.right
			anchors.bottom: backButtonSeparator.bottom
            anchors.right: parent.right

            textEchoMode: TextInput.Normal
            inputStyleName: "textInputLineStyle"
            emptyString: qsTr("Please enter the network password", "inputLineContext")

            specialSize: HmiGui.VerySmall
            specialShape: HmiGui.Square
            lettersSize: HmiGui.Smaller
            lettersShape: HmiGui.Square
            numbersSize: HmiGui.Smaller
            numbersShape: HmiGui.Square
            returnSize: HmiGui.InvalidSize
            returnShape: HmiGui.InvalidShape
            returnVariation: HmiGui.AlternativeButtonVariation
            returnActive: (input.text.length >= 8 && input.text.length <= 63)
            returnText: qsTr("Done")
            rightToLeftLayoutAllowed: false
            backSpaceButton.layoutMirroringSupported: false

            onReturnPressed: {
                ViewController.dismissPopup(root.instanceId)
                setSSIDPassword(passwordInput.input.text)
            }
        }

        Keyboard {
            id: keyboard
            anchors.bottom: parent.bottom
            anchors.bottomMargin: UiTheme.styleRoot.generalMarginSmall
            input: passwordInput.input
            backgroundRendered: false
            useGlobalKeyboardManager: false
            specialSwitchEnabled: false
            
            controlsRowSpacing: UiTheme.styleRoot.generalMarginSmall
            manager: KeyboardManager {
                sourceId: "QWERTY_simplified"
            }
        }
    }

    function setSSIDPassword(ssidPassword) {
        var xhr = new XMLHttpRequest();
        xhr.open("PUT", "file:///fs/tmpfs/commands");
        xhr.send("/fs/mp/scripts/fmods/ap_mode.sh setSSIDPassword " + ssidPassword);
    }
}
