#!/bin/bash

# --- 1. Configuration du script ---
ENVS=("Sylvain" "Olivier" "JC")
MAIN_DIR="ansible-docker-tp"
BASE_PATH="/opt" # Modifiez si vos dossiers ne sont pas sous /opt

# --- 2. Contenu des fichiers ---

# Dockerfile.ssh_base (Image de base avec SSH pour les CIBLES)
DOCKERFILE_CONTENT=$(cat <<'EOF'
# Dockerfile.ssh_base: Image pour les cibles Ansible (Web, Tomcat, Postgres)
FROM debian:12-slim

# Installe OpenSSH Server, sudo, et outils de base
RUN apt-get update && \
    apt-get install -y openssh-server sudo net-tools iproute2 locales vim python3 python3-pip && \
    apt-get clean && \
    rm -rf /var/lib/apt/lists/*

RUN ssh-keygen -A

# Crée l'utilisateur 'ansible' (mot de passe: ansible, sudo sans mot de passe)
RUN useradd -m -s /bin/bash ansible && \
    echo "ansible:ansible" | chpasswd && \
    echo "ansible ALL=(ALL) NOPASSWD: ALL" >> /etc/sudoers.d/ansible

# Active la connexion par mot de passe
RUN sed -i 's/#PasswordAuthentication yes/PasswordAuthentication yes/' /etc/ssh/sshd_config
RUN mkdir -p /var/run/sshd
EXPOSE 22

CMD ["/usr/sbin/sshd", "-D"]
EOF
)

# docker-compose.yml (Configuration des services - CORRIGÉ pour ans01)
COMPOSE_CONTENT=$(cat <<'EOF'
version: '3.8'

services:
  # 1. Serveur de Contrôle Ansible (ans01)
  ans01:
    # Utilise une image Debian 12 (plus récente) comme base
    image: debian:12-slim
    container_name: ans01_${COMPOSE_PROJECT_NAME}
    # COMMANDE CORRIGÉE : Installe le client SSH et Ansible ENSEMBLE via APT
    command: /bin/bash -c "apt-get update && apt-get install -y openssh-client iputils-ping ansible sshpass && tail -f /dev/null"
    volumes:
      - ./ansible:/etc/ansible
    networks:
      - ansiblenet

  # --- Les Cibles à Déployer par Ansible (Utilisent l'image SSH) ---

  web01:
    build: { context: ., dockerfile: Dockerfile.ssh_base }
    container_name: web01_${COMPOSE_PROJECT_NAME}
    networks:
      - ansiblenet
  web02:
    build: { context: ., dockerfile: Dockerfile.ssh_base }
    container_name: web02_${COMPOSE_PROJECT_NAME}
    networks:
      - ansiblenet

  tomcat01:
    build: { context: ., dockerfile: Dockerfile.ssh_base }
    container_name: tomcat01_${COMPOSE_PROJECT_NAME}
    networks:
      - ansiblenet
  tomcat02:
    build: { context: ., dockerfile: Dockerfile.ssh_base }
    container_name: tomcat02_${COMPOSE_PROJECT_NAME}
    networks:
      - ansiblenet

  postgres01:
    build: { context: ., dockerfile: Dockerfile.ssh_base }
    container_name: postgres01_${COMPOSE_PROJECT_NAME}
    networks:
      - ansiblenet

networks:
  ansiblenet:
    driver: bridge
EOF
)

# ansible/hosts (Inventaire Ansible)
HOSTS_CONTENT=$(cat <<'EOF'
[webservers]
web01
web02

[appservers]
tomcat01
tomcat02

[databases]
postgres01

[all:vars]
ansible_user=ansible
ansible_password=ansible
ansible_port=22
ansible_connection=ssh
ansible_ssh_extra_args='-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null'
EOF
)

# ansible/site.yml (Playbook de test)
PLAYBOOK_CONTENT=$(cat <<'EOF'
---
- name: Test de connectivite
  hosts: all
  become: yes
  tasks:
    - name: Verifier la connexion
      ansible.builtin.ping:
EOF
)

# --- 3. Remplissage des dossiers pour chaque environnement ---
echo "Preparation des environnements Ansible sous ${BASE_PATH}..."

for ENV in "${ENVS[@]}"; do
    DIR_NAME="${MAIN_DIR}_${ENV}"
    FULL_PATH="${BASE_PATH}/${DIR_NAME}"
    
    echo "  -> Preparation de l'environnement: ${FULL_PATH}"
    
    # Création du sous-dossier Ansible (si non existant)
    mkdir -p "${FULL_PATH}/ansible"
    
    # Création des fichiers
    echo "${DOCKERFILE_CONTENT}" > "${FULL_PATH}/Dockerfile.ssh_base"
    echo "${COMPOSE_CONTENT}" > "${FULL_PATH}/docker-compose.yml"
    echo "${HOSTS_CONTENT}" > "${FULL_PATH}/ansible/hosts"
    echo "${PLAYBOOK_CONTENT}" > "${FULL_PATH}/ansible/site.yml"
done

echo "✅ Les 3 environnements sont prets a etre lances."
