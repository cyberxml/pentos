import QtQuick 2.0;
import calamares.slideshow 1.0;

Presentation
{
    id: presentation

    function nextSlide() {
        presentation.goToNextSlide();
    }

    Timer {
        id: advanceTimer
        interval: 6000
        running: presentation.activatedInCalamares
        repeat: true
        onTriggered: nextSlide()
    }

    Slide {
        Image {
            id: background
            source: "banner.png"
            width: 320; height: 120
            fillMode: Image.PreserveAspectFit
            anchors.centerIn: parent
        }
        Text {
            anchors.horizontalCenter: background.horizontalCenter
            anchors.top: background.bottom
            anchors.topMargin: 20
            text: "Welcome to PentOS Security OS<br/>Deploying the hardened penetration testing and auditing environment."
            wrapMode: Text.WordWrap
            width: presentation.width - 40
            horizontalAlignment: Text.Center
            font.pixelSize: 14
        }
    }

    Slide {
        Text {
            anchors.centerIn: parent
            text: "Comprehensive Security & Exploitation Suite<br/><br/>Preloaded with verified security tools, frameworks, and assessment utilities."
            wrapMode: Text.WordWrap
            width: presentation.width - 40
            horizontalAlignment: Text.Center
            font.pixelSize: 15
        }
    }

    Slide {
        Text {
            anchors.centerIn: parent
            text: "Enterprise Compliance & System Hardening<br/><br/>Hardened baseline with CIS / DISA STIG controls, audit logging, and crypto policies."
            wrapMode: Text.WordWrap
            width: presentation.width - 40
            horizontalAlignment: Text.Center
            font.pixelSize: 15
        }
    }

    function onActivate() {
        presentation.currentSlide = 0;
    }

    function onLeave() {
    }
}
